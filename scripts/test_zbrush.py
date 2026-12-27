"""Exercise a ZBrush SDK stand-in and, when requested, the real Blender jobs."""

import io
import json
import math
import os
from pathlib import Path
import runpy
import struct
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

PLUGIN = Path(__file__).resolve().parents[1] / "first-party" / "zbrush-bridge"
bridge = SimpleNamespace(**runpy.run_path(str(PLUGIN / "blender/exchange.py")))
edit = runpy.run_path(str(PLUGIN / "zbrush/edit.py"))["start"]
MANIFEST = json.loads((PLUGIN / "cashel-plugin.json").read_text())
TOOLS = {part["id"]: part for part in MANIFEST["studio_parts"] if part["kind"] == "tool"}


def rock(n=24):
    """A closed, ridged mesh in a deliberately asymmetric position."""
    lines = ["v 2 1 0"]
    for row in range(1, n):
        t = math.pi * row / n
        for col in range(n):
            angle = 2 * math.pi * col / n
            radius = math.sin(t) * (1 + 0.08 * math.sin(5 * angle))
            lines.append(f"v {2+radius*math.cos(angle)} {math.cos(t)} {radius*math.sin(angle)}")
    lines.append("v 2 -1 0")
    for col in range(n):
        a, b = 2 + col, 2 + (col+1) % n
        lines.append(f"f 1 {b} {a}")
        for _ in range(n-2):
            lines.append(f"f {a} {b} {b+n} {a+n}")
            a += n
            b += n
        lines.append(f"f {a} {b} {2 + n*(n-1)}")
    return "\n".join(lines)


def change_json(data, mutate):
    doc, binary = bridge.header(data)
    mutate(doc)
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(text) + len(binary), len(text), b"JSON")
            + text + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


class Commands:
    def __init__(self):
        self.tool = 55
        self.buttons = {}
        self.messages = []
        self.asked = []
        self.answer = True
        self.pending = ""

    def set_next_filename(self, value=""):
        self.pending = value

    def get_next_filename(self):
        return self.pending

    def press(self, command):
        path = Path(self.pending)
        self.pending = ""
        if command == "Tool:Import":
            self.source = path.read_text()
        elif command == "Tool:Export":
            path.write_text(rock())
        else:
            raise AssertionError(command)

    def get_subtool_id(self):
        return self.tool

    def exists(self, item):
        return item in self.buttons

    def add_button(self, name, tip, callback):
        self.buttons[name] = callback
        return True

    def message_ok(self, message):
        self.messages.append(message)

    def message_ok_cancel(self, message):
        self.asked.append(message)
        return self.answer

    def send(self, name):
        self.buttons["ZScript:" + name](name)


class SculptTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.work = self.root / "work" / bridge.PLUGIN / "island"
        self.work.mkdir(parents=True)
        self.folder = self.root / "jobs" / ("a" * 24)
        self.folder.mkdir(parents=True)
        for directory in ("out", "back"):
            (self.folder / directory).mkdir()
        path = self.root / "rock.obj"
        path.write_text(rock(6))
        self.source = self.folder / "out/rock.glb"
        self.source.write_bytes(bridge.from_obj(path))
        self.output = self.folder / "back/rock.glb"
        self.json = self.folder / "job.json"
        self.job = {
            "layout": 1, "plugin": bridge.PLUGIN, "job": self.folder.name, "game": "island",
            "work": str(self.work), "tool": "sculpt_in_zbrush", "way": "open", "arguments": {},
            "objects": [{"kind": "model", "asset": "rock", "file": "out/rock.glb",
                         "back": "back/rock.glb", "link": "island/rock"}],
        }
        self.json.write_text(json.dumps(self.job))
        self.sdk = Commands()

    def open(self):
        with patch.dict(os.environ, CASHEL_BRIDGE_JOB=str(self.folder)):
            edit(self.sdk, bridge)

    def test_failed_transfer_clears_the_filename_preset(self):
        for failure in (None, RuntimeError("cancelled")):
            with self.subTest(failure=failure):
                self.sdk = Commands()
                with patch.object(self.sdk, "press", side_effect=failure):
                    with self.assertRaises((bridge.Problem, RuntimeError)):
                        self.open()
                self.assertEqual(self.sdk.get_next_filename(), "")
                self.open()
                with patch.object(self.sdk, "press", side_effect=failure):
                    self.sdk.send("Send full sculpt")
                self.assertEqual(self.sdk.get_next_filename(), "")
                self.assertFalse(self.output.exists())

    def test_incomplete_registration_cannot_save(self):
        for fail_at in (1, 2):
            self.sdk = Commands()
            register = self.sdk.add_button

            def install(name, tip, callback):
                if len(self.sdk.buttons) + 1 == fail_at:
                    return False
                return register(name, tip, callback)

            with self.subTest(fail_at=fail_at), patch.object(self.sdk, "add_button", install):
                with self.assertRaisesRegex(bridge.Problem, "Close ZBrush"):
                    self.open()
                self.assertEqual(self.sdk.messages, [])
                if fail_at == 2:
                    self.sdk.send("Keep sculpt for bake")
                    self.assertIn("Close ZBrush", self.sdk.messages[-1])
                self.assertEqual(list(self.work.iterdir()), [])
                self.assertFalse(self.output.exists())

    def test_sculpt_save_reopen_and_return(self):
        self.open()
        self.assertIn("v 2 1 0", self.sdk.source)
        self.assertEqual(self.sdk.source.count("f "), 60)
        self.sdk.tool = 6
        self.sdk.send("Send full sculpt")
        self.assertIn("original imported", self.sdk.messages[-1])
        self.assertFalse(self.output.exists())
        self.sdk.tool = 55
        self.sdk.send("Keep sculpt for bake")
        self.assertFalse(self.output.exists())
        # The same window again could lose what is open in it. A new one starts from the sculpt.
        with self.assertRaisesRegex(bridge.Problem, "close ZBrush"):
            self.open()
        self.sdk = Commands()
        self.open()
        self.assertEqual(self.sdk.source.count("f "), 1104)
        self.sdk.send("Send full sculpt")
        self.assertEqual(bridge.Job(self.folder, True).sculpt(), self.output.read_bytes())
        self.source.write_bytes(self.output.read_bytes())
        self.assertEqual(bridge.Job(self.folder, True).sculpt(), self.source.read_bytes())
        self.source.write_bytes(change_json(self.source.read_bytes(), lambda d: d.update(scene=1)))
        with self.assertRaisesRegex(bridge.Problem, "No saved sculpt"):
            bridge.Job(self.folder, True).sculpt()

    def test_keep_after_live_return_and_undo(self):
        job = bridge.Job(self.folder, True)
        sent = change_json(job.model, lambda d: d["nodes"][0].update(scale=[2, 1, 1]))
        local = change_json(job.model, lambda d: d["nodes"][0].update(scale=[3, 1, 1]))
        job.save(sent, True)
        self.source.write_bytes(self.output.read_bytes())
        job.save(local, False)
        self.assertEqual(self.output.read_bytes(), sent)
        self.assertEqual(bridge.Job(self.folder, True).sculpt(), local)
        job.save(local, True)
        self.assertEqual(self.output.read_bytes(), local)
        # Undo returns Studio to the previous live output.
        self.assertEqual(bridge.Job(self.folder, True).sculpt(), local)
        self.source.write_bytes(self.output.read_bytes())
        self.assertEqual(bridge.Job(self.folder, True).sculpt(), local)

    def test_the_artist_is_asked_before_a_model_comes_in(self):
        for answer in (False, 0, None):
            self.sdk = Commands()
            self.sdk.answer = answer
            with self.subTest(answer=answer), self.assertRaisesRegex(bridge.Problem, "Nothing was brought in"):
                self.open()
            self.assertIn("replace the one selected", self.sdk.asked[0])
            self.assertFalse(hasattr(self.sdk, "source"))
            self.assertEqual(self.sdk.buttons, {})
        # A window that can't say whether it holds a model is asked about all the same.
        self.sdk = Commands()
        with patch.object(self.sdk, "exists", side_effect=RuntimeError):
            self.open()
        self.assertEqual(len(self.sdk.asked), 1)

    def test_the_artist_is_told_which_sculpt_came_in(self):
        self.open()
        self.assertTrue(self.sdk.messages[-1].startswith("Place the imported tool"))
        self.sdk.send("Keep sculpt for bake")
        self.sdk = Commands()
        self.open()
        self.assertTrue(self.sdk.messages[-1].startswith("This is the sculpt you last kept"))
        self.source.write_bytes(change_json(self.source.read_bytes(), lambda d: d.update(scene=0, extras={})))
        self.sdk = Commands()
        self.open()
        self.assertIn("your kept sculpt was left out", self.sdk.messages[-1])

    def test_asset_isolation(self):
        self.open()
        self.sdk.send("Keep sculpt for bake")
        (self.folder / "out/other.glb").write_bytes(self.source.read_bytes())
        self.job["objects"][0].update(asset="other", link="island/other", file="out/other.glb", back="back/other.glb")
        self.json.write_text(json.dumps(self.job))
        with self.assertRaisesRegex(bridge.Problem, "No saved sculpt"):
            bridge.Job(self.folder, True).sculpt()

    def test_older_window_and_bad_hash_refused(self):
        old = bridge.Job(self.folder, True)
        self.open()
        self.sdk.send("Keep sculpt for bake")
        with self.assertRaises(bridge.Problem):
            old.save(old.model, True)
        current = bridge.Job(self.folder, True)
        current.copy_path(current.state["slot"]).write_bytes(current.model)
        with self.assertRaises(bridge.Problem):
            current.sculpt()
        self.assertFalse(self.output.exists())

    def test_rotation_and_concurrent_save(self):
        job = bridge.Job(self.folder, True)
        for x in range(5):
            data = change_json(job.model, lambda d: d["nodes"][0].update(scale=[x + 1, 1, 1]))
            job.save(data, True)
        self.assertEqual(len(list(self.work.glob("*.glb"))), 2)
        self.assertEqual(job.sculpt(), data)
        with job.updating():
            with self.assertRaisesRegex(bridge.Problem, "Another sculpt"):
                bridge.Job(self.folder, True).save(job.model, True)
        self.assertEqual(job.sculpt(), data)

    def test_mesh_transform(self):
        data = change_json(self.source.read_bytes(), lambda d: d["nodes"][0].update(
            scale=[-1, 1, 1], translation=[2, 0, 0]))
        text = io.StringIO()
        bridge.write_obj(data, text)
        self.assertTrue(text.getvalue().startswith("v 0 1 0"))
        self.assertIn("f 1 2 3\n", text.getvalue())

    def test_unsafe_inputs(self):
        for key, value in (("job", "bad"), ("way", "job"), ("work", str(self.root)),
                           ("arguments", {"asset": "other"}), ("arguments", {"path": "out/rock.glb"})):
            self.json.write_text(json.dumps({**self.job, key: value}))
            with self.assertRaises(bridge.Problem):
                self.open()
        self.json.write_text(json.dumps(self.job))
        original = self.source.read_bytes()
        for mutate in (
            lambda d: d.update(images=[{"uri": "file:///source"}]),
            lambda d: d.update(animations=[{}]),
            lambda d: d.update(skins=[{}]),
            lambda d: d["meshes"][0]["primitives"][0].update(targets=[{}]),
            lambda d: d["nodes"][0].update(children=[0]),
            lambda d: d["nodes"][0].update(children=[0] * 10000),
            lambda d: d["bufferViews"][0].update(byteLength=3),
            lambda d: d["accessors"][0].update(count=999999999),
        ):
            self.source.write_bytes(change_json(original, mutate))
            with self.assertRaises(bridge.Problem):
                self.open()
        self.assertFalse(hasattr(self.sdk, "source"))

    def test_link_refused(self):
        try:
            self.output.symlink_to(self.source)
        except OSError:
            self.skipTest("Links unavailable")
        with self.assertRaises(bridge.Problem):
            self.open()

    def test_obj_sanitized(self):
        path = self.root / "rock.obj"
        path.write_text("mtllib private.mtl\ncall untrusted.obj\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1/2/3 2/5/6 3/7/8\n")
        text = io.StringIO()
        bridge.write_obj(bridge.from_obj(path), text)
        self.assertEqual(text.getvalue(), "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
        for value in ("v nan 0 0\n", "f 1 2 4\n", "f 1 1 2\n"):
            path.write_text("v 0 0 0\nv 1 0 0\nv 0 1 0\n" + value)
            with self.assertRaises(bridge.Problem):
                bridge.from_obj(path)

    def test_manifest(self):
        self.assertEqual({"sculpt_in_zbrush", "decimate_sculpt", "remesh_sculpt", "export_sculpt"}, set(TOOLS))
        for tool in TOOLS.values():
            self.assertTrue((PLUGIN / tool["script"]).is_file())
            self.assertTrue((PLUGIN / tool["input"]).is_file())
            self.assertEqual(tool["bridge"], "zbrush" if tool.get("app") == "open" else "blender")
            self.assertEqual({f["socket"] for f in tool["faces"]},
                             {"tab.assets.item", "tab.objects.item", "assistant.commands"})

    @unittest.skipUnless(os.environ.get("CASHEL_BLENDER"), "Set CASHEL_BLENDER to test real jobs")
    def test_real_blender(self):
        self.open()
        self.sdk.send("Keep sculpt for bake")
        adapter = json.loads((PLUGIN / "blender/bridge.json").read_text())
        env = dict(os.environ, HOME=str(self.root), CASHEL_BRIDGE_JOB=str(self.folder),
                   OPENBLAS_NUM_THREADS="1")
        for tool in ("decimate_sculpt", "remesh_sculpt", "export_sculpt"):
            with self.subTest(tool=tool):
                self.output.unlink(missing_ok=True)
                reply = self.folder / "said.json"
                reply.unlink(missing_ok=True)
                args = {} if tool == "export_sculpt" else {"keep": 0.4, "resolution": 128}
                if tool == "remesh_sculpt":
                    args.update(cells=20)
                self.job.update(way="job", tool=tool, arguments=args)
                self.json.write_text(json.dumps(self.job))
                script = str(PLUGIN / TOOLS[tool]["script"])
                options = [v.replace("${script}", script).replace("${job}", str(self.folder))
                           for v in adapter["job"]]
                proc = subprocess.run([os.environ["CASHEL_BLENDER"], "--threads", "2", *options],
                                      cwd=self.folder, env=env, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True, timeout=100)
                self.assertEqual(proc.returncode, 0, proc.stdout[-2000:])
                self.assertIn("says", json.loads(reply.read_text()), reply.read_text() + proc.stdout[-2000:])
                doc, binary = bridge.header(self.output.read_bytes())
                text = io.StringIO()
                bridge.write_obj(self.output.read_bytes(), text)
                xs = [float(line.split()[1]) for line in text.getvalue().splitlines() if line.startswith("v ")]
                self.assertTrue(0.5 < min(xs) < 1.5 and 2.5 < max(xs) < 3.5)
                mesh, = doc["meshes"]
                primitive, = mesh["primitives"]
                count = doc["accessors"][primitive["indices"]]["count"] // 3
                if tool == "export_sculpt":
                    self.assertEqual(count, 1104)
                else:
                    self.assertTrue(0 < count < 1104)
                    self.assertIn("TEXCOORD_0", primitive["attributes"])
                    material = doc["materials"][primitive["material"]]
                    for name in ("normalTexture", "occlusionTexture"):
                        texture = doc["textures"][material[name]["index"]]
                        image = doc["images"][texture["source"]]
                        view = doc["bufferViews"][image["bufferView"]]
                        self.assertGreater(view["byteLength"], 512, "expected detail beyond a flat fill")
                        start = view["byteOffset"]
                        self.assertEqual(binary[start:start + 4], b"\x89PNG")
                        self.assertEqual(struct.unpack_from(">II", binary, start + 16), (128, 128))
                self.source.write_bytes(self.output.read_bytes())


if __name__ == "__main__":
    unittest.main()
