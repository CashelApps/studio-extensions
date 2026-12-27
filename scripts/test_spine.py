"""Synthetic Spine exports through the same isolated interpreter as the Studio tools."""

import base64
import json
import os
from pathlib import Path
import runpy
import struct
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
import zlib


PLUGIN = Path(__file__).resolve().parents[1] / "first-party" / "spine-bridge"
MANIFEST = json.loads((PLUGIN / "cashel-plugin.json").read_text())
ADAPTER = json.loads((PLUGIN / MANIFEST["studio_parts"][0]["adapter"]).read_text())
TOOLS = {part["id"]: part for part in MANIFEST["studio_parts"][1:]}
MODULE = runpy.run_path(str(PLUGIN / TOOLS["import_spine"]["script"]))


def png(width=2, colour=b"\x47\x1e\xf3\xff"):
    def chunk(name, data=b""):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))

    header = struct.pack(">IIBBBBB", width, 1, 8, 6, 0, 0, 0)
    pixels = zlib.compress(b"\0" + colour * width)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", pixels) + chunk(b"IEND")


def rig(degrees=60):
    return {
        "skeleton": {"spine": "4.2.40", "images": "../ignored"},
        "bones": [{"name": "root", "x": 50}, {"name": "fin", "parent": "root", "x": 50, "rotation": 90}],
        "slots": [{"name": "ink", "bone": "fin", "attachment": "line"}],
        "skins": [{"name": "default", "attachments": {"ink": {"line": {"width": 40, "height": 80}}}}],
        "animations": {"flap": {"bones": {"fin": {"rotate": [{}, {"time": .75, "value": degrees}]}}}}
    }


def convert(doc, sheet=None, **options):
    return json.loads(MODULE["convert"](json.dumps(doc).encode(), sheet, png(), "kite.png", options))


class Rig(unittest.TestCase):
    def test_uses_spine_rest_pose_scale_and_angle_on_their_own_timelines(self):
        doc = rig()
        doc["bones"][1]["scaleY"] = 2
        doc["animations"]["flap"]["bones"]["fin"].update(
            translate=[{"time": .25, "y": 20}, {"time": 1, "x": 2}],
            scale=[{"x": .5}, {"time": 1, "y": .5}])
        doc["animations"]["rest"] = {"bones": {"root": {"rotate": [{"angle": 5}]}}}
        result = convert(doc, animation="rest", pixels_per_tile=50)
        self.assertEqual(result["animation"], "rest")
        self.assertEqual(base64.b64decode(result["png"], validate=True), png())
        skeleton = json.loads(result["skeleton"])
        self.assertEqual(skeleton["bones"][1]["parent"], "root")
        mesh = skeleton["meshes"][0]
        self.assertEqual(mesh["bone"], "fin")
        px, py = mesh["vertices"][0]
        self.assertAlmostEqual(px, .4)
        self.assertAlmostEqual(py, -.4)
        self.assertEqual(mesh["uvs"], [[0, 0], [0, 1], [1, 1], [1, 0]])
        clip = skeleton["animations"]["flap"]
        self.assertEqual((clip["duration"], clip["iterations"]), (1, "Infinity"))
        self.assertEqual(clip["keyframes"], [
            {"offset": 0, "fin.rotation": 90, "fin.scale": [.5, 2]},
            {"offset": 0, "fin.position": [1, 0], "easing": "step-end"},
            {"offset": .25, "fin.position": [1, .4]},
            {"offset": .75, "fin.rotation": 150},
            {"offset": 1, "fin.position": [1.04, 0], "fin.scale": [1, 1]}
        ])

    def test_uses_selected_skin_with_default_fallback_and_slot_order(self):
        doc = rig()
        doc["slots"].append({"name": "extra", "attachment": "dot", "bone": "root", "color": "FFFFFF80"})
        doc["skins"][0]["attachments"]["extra"] = {"dot": {"width": 1, "height": 1}}
        doc["skins"].append({"name": "red", "attachments": {
            "ink": {"line": {"path": "red/ink", "width": 2, "height": 2}}
        }})
        atlas = b"kite.png\nsize: 2, 1\nred/ink\n bounds: 1,0,1,1\ndot\n xy: 0,0\n size: 1,1\n"
        meshes = json.loads(convert(doc, atlas, skin="red")["skeleton"])["meshes"]
        self.assertEqual([m["name"] for m in meshes], ["ink", "extra"])
        self.assertEqual(meshes[0]["uvs"][0], [.5, 0])
        self.assertEqual(meshes[1]["uvs"][2], [.5, 1])
        self.assertAlmostEqual(meshes[1]["opacity"], 128 / 255)
        for sheet in (None, atlas.replace(b"red/ink", b"unknown"), atlas.replace(b"2, 1", b"9, 9"),
                      atlas + b"rotate: true\n", atlas + b"offsets: 1,0,1,1\n", atlas + b"\npage2.png\n",
                      atlas.replace(b"kite.png", b"../bad.png")):
            with self.assertRaises(MODULE["Problem"]):
                convert(doc, sheet, skin="red")

    def test_unweighted_and_weighted_mesh_bindings(self):
        doc = rig()
        part = {"type": "mesh", "uvs": [0, 0, 0, 1, 1, 1], "triangles": [0, 1, 2],
                "vertices": [0, 0, 0, -100, 100, -100]}
        doc["skins"][0]["attachments"]["ink"]["line"] = part
        mesh = json.loads(convert(doc)["skeleton"])["meshes"][0]
        self.assertEqual(mesh["bone"], "fin")
        self.assertAlmostEqual(mesh["vertices"][1][0], 2)
        part["vertices"] = [1, 0, 0, 0, 1, 2, 0, 50, 0, .7, 1, 0, 0, .3, 1, 1, 100, 0, 1]
        mesh = json.loads(convert(doc)["skeleton"])["meshes"][0]
        self.assertEqual(mesh["weights"], [{"root": 1}, {"root": .7, "fin": .3}, {"fin": 1}])
        self.assertEqual(mesh["vertices"], [[.5, 0], [1, 0], [1, 1]])
        for i, value in [(0, 5), (1, 2), (4, -1), (9, .1), (10, 0)]:
            with self.subTest(i=i), self.assertRaises(MODULE["Problem"]):
                old, part["vertices"][i] = part["vertices"][i], value
                try:
                    convert(doc)
                finally:
                    part["vertices"][i] = old

    def test_converts_spine_4_curve_and_spine_3_8_angle(self):
        doc = rig()
        keys = doc["animations"]["flap"]["bones"]["fin"]["rotate"]
        keys[0]["curve"] = [.1875, 0, .5625, 60]
        frames = json.loads(convert(doc)["skeleton"])["animations"]["flap"]["keyframes"]
        self.assertEqual(frames[0]["easing"], "cubic-bezier(0.25,0,0.75,1)")
        doc["skeleton"]["spine"] = "3.8.90"
        keys[:] = [{"curve": "stepped"}, {"time": .5, "angle": -30}]
        frames = json.loads(convert(doc)["skeleton"])["animations"]["flap"]["keyframes"]
        self.assertEqual(frames[0]["easing"], "step-end")
        self.assertEqual(frames[1]["fin.rotation"], 60)

    def test_separate_axes_keep_unkeyed_rest_and_relative_y_curve(self):
        doc = rig()
        tracks = doc["animations"]["flap"]["bones"]["fin"]
        tracks["translatey"] = [{"curve": [.25, 0, .75, 10]}, {"time": 1, "value": 10}]
        tracks["scalex"] = [{}, {"time": 1, "value": 2}]
        tracks["scaley"] = [{}, {"time": 1, "value": .75}]
        frames = json.loads(convert(doc)["skeleton"])["animations"]["flap"]["keyframes"]
        initial = next(key for key in frames if key["offset"] == 0 and "fin.position" in key)
        self.assertEqual(initial["easing"], "cubic-bezier(0.25,0,0.75,1)")
        self.assertEqual(frames[-1]["fin.position"], [.5, .1])
        self.assertEqual(frames[-1]["fin.scale"], [2, .75])
        tracks["scaley"][1]["time"] = 2
        with self.assertRaisesRegex(MODULE["Problem"], "same key times"):
            convert(doc)

    def test_refuses_unsupported_features_unknown_names_and_bad_numbers(self):
        for options in ({"animation": "missing"}, {"skin": "green"}, {"pixels_per_tile": 0},
                        {"pixels_per_tile": True}):
            with self.assertRaises(MODULE["Problem"]):
                convert(rig(), **options)
        for key, value in [("ik", [{}]), ("bones", [{"name": "root", "parent": "fin"}]),
                           ("bones", [{"name": "root", "shearX": 20}]), ("animations", {}),
                           ("animations", {"bad": {"slots": {"fin": []}}})]:
            with self.subTest(key=key), self.assertRaises(MODULE["Problem"]):
                convert({**rig(), key: value})
        for value in (float("inf"), float("nan"), True, 1e12, "100"):
            with self.assertRaises(MODULE["Problem"]):
                convert(rig(value))
        with self.assertRaises(MODULE["Problem"]):
            MODULE["parse"](b'{"bones":[],"bones":[]}')


class Job(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "A game with spaces"
        self.work = self.root / "work" / MANIFEST["id"] / "game"
        self.export = self.work / "kite"
        self.export.mkdir(parents=True)
        self.doc = self.export / "kite.json"
        self.page = self.export / "kite.png"
        self.marker = self.export / "WATCHING.txt"
        self.status = self.export / "Status.txt"
        self.doc.write_text(json.dumps(rig()))
        self.page.write_bytes(png())

    def prepare(self, tool="import_spine", code="a"):
        part = TOOLS[tool]
        way = part.get("app", "job")
        job = self.root / "jobs" / (code * 24)
        (job / "back").mkdir(parents=True)
        (job / "out").mkdir()
        (job / "out/kite.png").write_bytes(png(1))
        spec = {"layout": 1, "game": "game", "job": job.name, "work": str(self.work),
                "tool": tool, "way": way, "plugin": MANIFEST["id"], "arguments": {"asset": "kite"},
                "objects": [{"asset": "kite", "kind": "image", "link": "game/kite",
                             "name": "Kite", "file": "out/kite.png", "back": "back/kite.rig"}]}
        args = [s.replace("${script}", str(PLUGIN / part["script"])).replace("${job}", str(job))
                for s in ADAPTER[way]]
        self.assertEqual(args[:3], ["-I", "-S", "-B"])
        self.job, self.spec, self.output = job, spec, job / "back/kite.rig"
        self.command = [sys.executable, *args]
        self.env = {**os.environ, "CASHEL_BRIDGE_JOB": str(job)}

    def start(self):
        (self.job / "job.json").write_text(json.dumps(self.spec))
        return subprocess.Popen(self.command, env=self.env, cwd=self.job, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE)

    def run_once(self, success=False):
        child = self.start()
        _, errors = child.communicate(timeout=5)
        self.assertEqual(child.returncode == 0, success, errors)
        self.assertEqual(self.output.exists(), success)
        self.assertNotIn(str(self.root).encode(), errors)

    def test_import_and_argument_validation(self):
        self.assertEqual(ADAPTER["brings"], ["rig"])
        self.assertEqual(ADAPTER["sends"], ["png"])
        self.prepare()
        self.run_once(True)
        self.assertEqual(json.loads(self.output.read_bytes()), convert(rig()))
        self.assertEqual((self.export / "Studio Source.png").read_bytes(), png(1))
        self.output.unlink()
        self.spec["arguments"]["path"] = "outside"
        self.run_once()
        self.spec["arguments"].pop("path")
        self.spec["objects"][0]["back"] = "back/other.rig"
        self.run_once()
        self.assertFalse(list(self.output.parent.iterdir()))
        self.spec["objects"][0]["back"] = "back/kite.rig"
        self.spec["work"] = str(self.root)
        self.run_once()
        self.assertFalse((self.root / "kite").exists())

    def test_wrong_session_or_missing_input_and_oversized_json(self):
        self.prepare()
        self.env["CASHEL_BRIDGE_JOB"] = str(self.root)
        self.run_once()
        self.env["CASHEL_BRIDGE_JOB"] = str(self.job)
        self.doc.unlink()
        self.run_once()
        self.doc.write_bytes(b" " * (2 * 1024 * 1024) + json.dumps(rig()).encode())
        self.run_once()
        self.doc.write_text(json.dumps(rig()))
        self.page.write_bytes(png()[:-1])
        self.run_once()

    def test_refuses_file_directory_and_hard_links(self):
        self.prepare()
        other = self.root / "other.png"
        self.page.rename(other)
        self.page.hardlink_to(other)
        self.run_once()
        self.page.unlink()
        try:
            self.page.symlink_to(other)
        except OSError as error:
            self.skipTest(f"Cannot create a symbolic link on this system ({error})")
        self.run_once()
        self.page.unlink()
        other.rename(self.page)
        elsewhere = self.root / "elsewhere"
        self.export.rename(elsewhere)
        self.export.symlink_to(elsewhere, target_is_directory=True)
        self.run_once()
        self.assertEqual((elsewhere / "kite.png").read_bytes(), png())

    def wait_for(self, condition):
        deadline = time.monotonic() + 6
        while time.monotonic() < deadline:
            if condition():
                return
            time.sleep(.05)
        self.fail("Timed out waiting for Bridge for Spine")

    def watch(self):
        self.prepare("watch_spine")
        watcher = self.start()

        def shutdown():
            if watcher.poll() is None:
                watcher.terminate()
            watcher.communicate(timeout=5)

        self.addCleanup(shutdown)
        self.wait_for(self.marker.exists)
        return watcher

    def test_two_exports_ignore_prior_and_failed_export_then_stop(self):
        watcher = self.watch()
        time.sleep(1.1)
        self.assertFalse(self.output.exists())
        self.doc.write_text(json.dumps(rig(15)))
        self.wait_for(self.output.exists)
        first = self.output.read_bytes()
        self.assertEqual(json.loads(first), convert(rig(15)))
        self.doc.write_text('{"bones":')
        self.wait_for(lambda: "Check the export" in self.status.read_text())
        self.assertEqual(self.output.read_bytes(), first)
        self.doc.write_text(json.dumps(rig(95)))
        self.wait_for(lambda: self.output.read_bytes() != first)
        self.assertEqual(json.loads(self.output.read_bytes()), convert(rig(95)))
        self.marker.unlink()
        self.assertEqual(watcher.wait(timeout=3), 0)

    def test_late_artwork_refreshes_the_same_export(self):
        watcher = self.watch()
        self.doc.write_text(json.dumps(rig(25)))
        self.wait_for(self.output.exists)
        # Re-encode the same size with a different colour and valid CRC.
        later = png(colour=b"\x28\x07\xc6\xff")
        self.page.write_bytes(later)
        self.wait_for(lambda: base64.b64decode(json.loads(self.output.read_bytes())["png"]) == later)
        self.marker.unlink()
        self.assertEqual(watcher.wait(timeout=3), 0)

    def test_a_watch_ends_once_studio_stops_writing_its_mark(self):
        self.prepare("watch_spine")
        (self.job / "job.json").write_text(json.dumps(self.spec))
        mark = self.job / ".studio-open"
        mark.write_text("open")
        now, ticks = [1000.0], []

        def tick(_):
            ticks.append(now[0])
            now[0] += 3000
            if len(ticks) <= 3:
                os.utime(mark, (len(ticks), len(ticks)))
            self.assertLess(len(ticks), 10)

        clock = MODULE["time"]
        with patch.object(clock, "sleep", tick), patch.object(clock, "monotonic", lambda: now[0]):
            MODULE["Export"](self.job).run()
        self.assertEqual(len(ticks), 5)
        self.assertFalse(self.marker.exists())
        self.assertIn("Studio closed", self.status.read_text())

    def test_another_folders_case_is_not_a_match(self):
        with self.assertRaises(MODULE["Problem"]):
            MODULE["exact_folder"](self.work / "Kite")

    def test_manual_import_replaces_watch(self):
        watcher = self.watch()
        previous = self.output
        self.prepare(code="b")
        self.run_once(True)
        self.assertEqual(watcher.wait(timeout=3), 0)
        self.assertFalse(self.marker.exists())
        self.assertFalse(previous.exists())


if __name__ == "__main__":
    unittest.main()
