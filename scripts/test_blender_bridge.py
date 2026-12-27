"""Blender bridge safety tests and optional headless round trips (BLENDER_BIN)."""

import importlib.util
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
from types import SimpleNamespace


ROOT = Path(__file__).resolve().parents[1] / "first-party" / "blender-bridge"
SCRIPTS = ROOT / "blender"
MANIFEST = json.loads((ROOT / "cashel-plugin.json").read_text())
TOOLS = {p["id"]: p for p in MANIFEST["studio_parts"] if p["kind"] == "tool"}
ADAPTER = json.loads((SCRIPTS / "bridge.json").read_text())


def module(name):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / (name + ".py"))
    result = importlib.util.module_from_spec(spec)
    with mock.patch.object(sys, "dont_write_bytecode", True):
        spec.loader.exec_module(result)
    return result


job = module("cashel_job")
with mock.patch.dict(sys.modules, {"bpy": SimpleNamespace(), "cashel_job": job}):
    operators = module("cashel_operators")


def glb(document):
    raw = json.dumps(document).encode()
    raw += b" " * (-len(raw) % 4)
    return struct.pack("<4sIII4s", b"glTF", 2, 20 + len(raw), len(raw), b"JSON") + raw


def glb_document(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20:20 + size])


def handoff(root, tool, ids, model, **args):
    name = f"{len(list((root / 'jobs').glob('*'))):024x}"
    work = root / "work" / job.PLUGIN / "sample"
    work.mkdir(parents=True, exist_ok=True)
    folder = root / "jobs" / name
    (folder / "out").mkdir(parents=True)
    (folder / "back").mkdir()
    entries = []
    for asset in ids:
        out = f"out/{asset}.glb"
        (folder / out).write_bytes(model)
        entries.append(dict(kind="model", name=asset, asset=asset, link=f"sample/{asset}",
                            file=out, back=f"back/{asset}.glb"))
    data = dict(layout=1, job=name, plugin=job.PLUGIN, tool=tool, game="sample",
                way="open" if tool == "edit_in_blender" else "job",
                arguments=args, objects=entries, work=str(work))
    (folder / "job.json").write_text(json.dumps(data))
    return folder


class Safety(unittest.TestCase):
    def test_batch_and_editor_limits(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            for tool, count, valid in (("edit_in_blender", 2, False), ("unwrap_model", 16, True),
                                       ("bake_model", 0, False), ("rig_model", 17, False)):
                folder = handoff(root, tool, [str(i) for i in range(count)], glb({}))
                if valid:
                    self.assertEqual(len(job.read_job(str(folder), tool)["objects"]), count)
                else:
                    with self.assertRaises(job.Problem):
                        job.read_job(str(folder), tool)

    def test_batch_summary_keeps_the_last_result(self):
        names = [f"model{i:059d}" for i in range(16)]
        operator = "Ran demo." + "a" * 123 + "."
        shared = job.batch_summary([(name, operator) for name in names])
        self.assertLessEqual(len(shared), 2000)
        self.assertIn(names[-1], shared)
        self.assertEqual(shared.count(operator), 1)
        varied = job.batch_summary([
            (name, f"QuadriFlow produced {100000+i:,} faces before GLB triangulation.")
            for i, name in enumerate(names)
        ])
        self.assertLessEqual(len(varied), 2000)
        for i in range(16):
            self.assertIn(f"{100000+i:,}", varied)

    def test_collisions_links_and_external_resources(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            for names, doc in ((["A", "a"], {}), (["a"], {"images": [{"uri": "file.png"}]}),
                               (["a"], {"buffers": [{"uri": "https://example.org/b.bin"}]})):
                folder = handoff(root, "rig_model", names, glb(doc))
                with self.assertRaises(job.Problem):
                    job.read_job(str(folder), "rig_model")
            folder = handoff(root, "rig_model", ["a", "b"], glb({}))
            path = folder / "job.json"
            data = json.loads(path.read_text())
            data["objects"][1]["back"] = "back/../a.glb"
            path.write_text(json.dumps(data))
            with self.assertRaises(job.Problem):
                job.read_job(str(folder), "rig_model")

    def test_embedded_data_and_file_limit(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp).resolve() / "asset.glb"
            path.write_bytes(glb({"images": [{"uri": "data:image/png;base64,QUJD"}]}))
            job.check_glb(str(path))
            for uri in ("data:../oops;base64,QUJD", "data:image/png;base64,../oops", "file:///oops"):
                path.write_bytes(glb({"extensions": {"demo": {"uri": uri}}}))
                with self.assertRaises(job.Problem):
                    job.check_glb(str(path))
            with mock.patch.object(os.path, "getsize", return_value=129 * 1024 * 1024):
                with self.assertRaisesRegex(job.Problem, "128 MiB"):
                    job.check_glb(str(path))

    def test_instances_are_charged_before_copying_shared_geometry(self):
        mesh = SimpleNamespace(vertices=range(400_000), loops=range(1_200_000))
        item = SimpleNamespace(data=mesh)
        job.check_mesh_budget([item] * 5, 200_000)
        with self.assertRaisesRegex(job.Problem, "instance"):
            job.check_mesh_budget([item] * 6)
        mesh.vertices = range(4)
        with self.assertRaisesRegex(job.Problem, "instance"):
            job.check_mesh_budget([item] * 6)
        mesh.loops = range(12)
        with self.assertRaisesRegex(job.Problem, "target"):
            job.check_mesh_budget([item] * 6, 200_000)
        with self.assertRaisesRegex(job.Problem, "instance"):
            job.check_mesh_budget([item] * 1025)

    def test_operator_settings_are_typed_and_bounded(self):
        def field(name, kind, **kw):
            return SimpleNamespace(identifier=name, type=kind, is_readonly=False, is_hidden=False, **kw)
        data = SimpleNamespace(properties=[field("steps", "INT", hard_min=1, hard_max=5),
                                           field("twist", "BOOLEAN"), field("title", "STRING", subtype="NONE")])
        values = {"steps": 4, "twist": False}
        self.assertEqual(operators.settings(data, values), values)
        for setting in ({"steps": True}, {"steps": 1.2}, {"steps": 8}, {"steps": float("nan")},
                        {"unknown": 1}, {"twist": 1}, {"title": "text"}, {"filepath": "/tmp"}):
            with self.assertRaises(job.Problem):
                operators.settings(data, setting)
        choices = {"mesh.test": "demo"}
        self.assertTrue(operators.permitted("mesh.test", "demo", data, choices))
        self.assertFalse(operators.permitted("mesh.test", "changed", data, choices))
        data.properties.append(field("path", "STRING", subtype="FILE_PATH"))
        self.assertFalse(operators.permitted("mesh.test", "demo", data, choices))

    def test_button_requires_local_choice_and_separate_approval(self):
        choice = {"button": {"operator": "demo.change", "settings": {"amount": 1.5}}}
        with self.assertRaises(job.Problem):
            operators.selection({}, {})
        with self.assertRaises(job.Problem):
            operators.selection({}, choice)
        choice["demo.change"] = "cashel_demo"
        self.assertEqual(operators.selection({}, choice), ("demo.change", {"amount": 1.5}))
        with self.assertRaises(job.Problem):
            operators.selection({"settings": {"amount": 1}}, choice)

    def test_operator_pagination(self):
        found = {f"demo.example_{i:03d}": ("demo", None, None) for i in range(270)}
        with mock.patch.object(operators, "registered", return_value=found), \
                mock.patch.object(operators, "approved", return_value={}):
            count = int(operators.describe({}).splitlines()[0].split("/")[-1])
            pages = [operators.describe({"page": i}) for i in range(1, count + 1)]
            self.assertTrue(all(len(page) < 2000 for page in pages))
            self.assertEqual([line.split()[0] for page in pages for line in page.splitlines()[1:]],
                             list(found))

    def test_manifest(self):
        for name, tool in TOOLS.items():
            self.assertTrue((ROOT / tool["script"]).is_file())
            self.assertEqual({face["socket"] for face in tool["faces"]},
                             {"tab.assets.item", "tab.objects.item", "assistant.commands"})
            fields = json.loads((ROOT / tool["input"]).read_text())["properties"]
            self.assertEqual("assets" in fields, name not in ("edit_in_blender", "blender_operators"))
            if "assets" in fields:
                self.assertEqual(fields["assets"]["maxItems"], 16, name)
        self.assertIn("--factory-startup", ADAPTER["job"])
        self.assertIn("--disable-autoexec", ADAPTER["job"])


# A tiny original Blender add-on for exercising discovery and opt-in dispatch.
DEMO = """
bl_info = {"name": "Demo", "blender": (4, 2, 0), "category": "Object"}
import bpy
class DEMO_OT_change(bpy.types.Operator):
    bl_idname = "demo.change"
    bl_label = "Change"
    amount: bpy.props.FloatProperty(default=1, min=0, max=2)
    direction: bpy.props.EnumProperty(items=[("UP", "Up", ""), ("DOWN", "Down", "")])
    def execute(self, context):
        context.active_object.location.x = self.amount if self.direction == "UP" else -self.amount
        context.active_object.modifiers.new("Reduce", "DECIMATE").ratio = 0.5
        return {"FINISHED"}
def register():
    bpy.utils.register_class(DEMO_OT_change)
def unregister():
    bpy.utils.unregister_class(DEMO_OT_change)
"""


@unittest.skipUnless(os.environ.get("BLENDER_BIN"), "Set BLENDER_BIN to run real Blender tests.")
class Headless(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(("BLENDER_", "XDG_", "CASHEL_"))}
        self.env.update(HOME=str(self.root), BLENDER_USER_CONFIG=str(self.root / "config"),
                        BLENDER_USER_SCRIPTS=str(self.root / "scripts"))
        scripts = self.root / "scripts" / "addons"
        scripts.mkdir(parents=True)
        (scripts / "cashel_demo.py").write_text(DEMO)
        self.launch(["-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
                     "--python-expr", """import bpy, os
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, calc_uvs=False)
bpy.ops.export_scene.gltf(filepath=os.path.join(os.environ['HOME'], 'example.glb'), export_format='GLB')
bpy.ops.preferences.addon_enable(module='cashel_demo')
bpy.ops.wm.save_userpref()
"""])
        self.model = (self.root / "example.glb").read_bytes()

    NOTED = """import bpy, os
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add()
cube = bpy.context.object
cube['cost'] = 3
cube.keyframe_insert('location', frame=0)
cube.location.x = 1
cube.keyframe_insert('location', frame=24)
action = cube.animation_data.action
action.name = 'step'
action['markers'] = {'Footstep': [0.25, 0.5]}
paint = bpy.data.materials.new('glow')
paint['cashel'] = {'shadow': 'none'}
cube.data.materials.append(paint)
bpy.ops.export_scene.gltf(filepath=os.path.join(os.environ['HOME'], 'noted.glb'), export_format='GLB',
                          export_extras=True)
"""

    def test_the_games_notes_come_back(self):
        self.launch(["-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
                     "--python-expr", self.NOTED])
        self.model = (self.root / "noted.glb").read_bytes()

        def check(doc):
            self.assertEqual(doc["nodes"][0]["extras"], {"cost": 3})
            self.assertEqual(doc["materials"][0]["extras"], {"cashel": {"shadow": "none"}})
            self.assertEqual(doc["animations"][0]["extras"], {"markers": {"Footstep": [0.25, 0.5]}})
        check(glb_document(self.root / "noted.glb"))
        check(self.bridge("unwrap_model")[1]["rock"])
        path = self.edit("bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)")
        check(glb_document(path / "back" / "rock.glb"))

    def edit(self, then):
        path = handoff(self.root, "edit_in_blender", ["rock"], self.model)
        self.launch(["-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
                     "-P", str(ROOT / TOOLS["edit_in_blender"]["script"]),
                     "--python-expr", "import bpy, os\n" + then, "--", str(path)])
        return path

    def test_another_windows_save_is_kept(self):
        self.edit("""path = bpy.data.filepath
folder = os.path.dirname(path)
kept = lambda: [n for n in os.listdir(folder) if '-previous-' in n]
bpy.ops.wm.save_as_mainfile(filepath=path)
bpy.ops.wm.save_as_mainfile(filepath=path)
assert not kept(), kept()
with open(path, 'ab') as file:
    file.write(b'theirs')
os.utime(path, (1, 1))
bpy.ops.wm.save_as_mainfile(filepath=path)
bpy.ops.wm.save_as_mainfile(filepath=path)
assert len(kept()) == 1, kept()
with open(os.path.join(folder, kept()[0]), 'rb') as file:
    assert file.read().endswith(b'theirs')
""")

    def test_another_windows_save_is_kept_when_it_cant_be_copied(self):
        self.edit("""import shutil
path = bpy.data.filepath
folder = os.path.dirname(path)
with open(path, 'ab') as file:
    file.write(b'theirs')
os.utime(path, (1, 1))
def full(source, target):
    open(target, 'wb').close()
    raise OSError(28, 'No space left on device')
shutil.copy2 = full
bpy.ops.wm.save_as_mainfile(filepath=path)
kept = [n for n in os.listdir(folder) if '-previous-' in n]
assert len(kept) == 1, kept
with open(os.path.join(folder, kept[0]), 'rb') as file:
    assert file.read().endswith(b'theirs')
with open(path, 'rb') as file:
    assert not file.read().endswith(b'theirs')
""")

    def test_the_models_file_is_followed_again_when_it_is_opened_again(self):
        self.edit("""import sys
path = bpy.data.filepath
back = os.path.join(sys.argv[-1], 'back', 'rock.glb')
def comes_back():
    try:
        os.unlink(back)
    except FileNotFoundError:
        return False
    return True
bpy.ops.wm.save_as_mainfile(filepath=path)
assert comes_back()
bpy.ops.wm.save_as_mainfile(filepath=path[:-6] + '-mine.blend', copy=True)
comes_back()
bpy.ops.wm.open_mainfile(filepath=path[:-6] + '-mine.blend')
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
assert not comes_back()
bpy.ops.wm.open_mainfile(filepath=path)
assert not comes_back()
bpy.ops.wm.save_as_mainfile(filepath=path)
assert comes_back()
bpy.ops.wm.revert_mainfile()
bpy.ops.wm.save_as_mainfile(filepath=path)
assert comes_back()
""")

    def launch(self, argv, success=True):
        result = subprocess.run([os.environ["BLENDER_BIN"], "-t", "2", *argv],
                                env=self.env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, timeout=100)
        self.assertEqual(result.returncode == 0, success, result.stdout[-3000:])

    def bridge(self, tool, names=("rock",), success=True, **args):
        path = handoff(self.root, tool, names, self.model, **args)
        script = ROOT / TOOLS[tool]["script"]
        self.launch([arg.replace("${script}", str(script)).replace("${job}", str(path))
                     for arg in ADAPTER["job"]], success)
        response = json.loads((path / "said.json").read_text())
        self.assertIn("says" if success else "problem", response)
        return response, {p.stem: glb_document(p) for p in (path / "back").glob("*.glb")}

    def test_jobs(self):
        for tool, args in (("lighten_model", {"keep": 0.5}), ("unwrap_model", {}),
                           ("rig_model", {"bones": 4}), ("bake_model", {"size": 64}),
                           ("retopologise_model", {"faces": 32})):
            with self.subTest(tool=tool):
                names = ["rock", "rock_copy"] if tool == "lighten_model" else ["rock"]
                response, returned = self.bridge(tool, names, **args)
                self.assertEqual(set(names), set(returned), response)
                doc = returned["rock"]
                prim = doc["meshes"][0]["primitives"][0]
                attrs = prim["attributes"]
                if tool == "lighten_model":
                    self.assertIn("triangles down to", response["says"])
                    self.assertLess(doc["accessors"][prim["indices"]]["count"], 240)
                if tool == "unwrap_model":
                    self.assertIn("TEXCOORD_0", attrs)
                if tool == "rig_model":
                    self.assertEqual(len(doc["skins"][0]["joints"]), 4)
                    self.assertTrue({"JOINTS_0", "WEIGHTS_0"} <= attrs.keys())
                if tool == "bake_model":
                    self.assertIn("occlusionTexture", doc["materials"][0])
                    self.assertIn("bufferView", doc["images"][0])
                if tool == "retopologise_model":
                    self.assertIn("QuadriFlow", response["says"])
                    self.assertNotEqual(doc["accessors"][prim["indices"]]["count"], 240)

    def test_addon(self):
        operator = "demo.change"
        response, returned = self.bridge("blender_operators", operator=operator)
        self.assertIn("amount FLOAT", response["says"])
        self.assertIn("UP|DOWN", response["says"])
        self.assertEqual(returned, {})
        _, returned = self.bridge("run_blender_operator", success=False, operator=operator)
        self.assertEqual(returned, {})
        (self.root / "config" / operators.LOCAL).write_text(json.dumps({
            operator: "cashel_demo",
            "button": {"operator": operator, "settings": {"amount": 0.75}},
        }))
        _, returned = self.bridge("run_blender_operator")
        self.assertEqual(returned["rock"]["nodes"][0]["translation"][0], 0.75)
        response, returned = self.bridge("run_blender_operator", operator=operator,
                                         settings={"amount": 1.5, "direction": "DOWN"})
        self.assertEqual(returned["rock"]["nodes"][0]["translation"][0], -1.5)
        index = returned["rock"]["meshes"][0]["primitives"][0]["indices"]
        self.assertLess(returned["rock"]["accessors"][index]["count"], 240)

    def test_linked_save(self):
        path = handoff(self.root, "edit_in_blender", ["rock"], self.model)
        script = ROOT / TOOLS["edit_in_blender"]["script"]
        self.launch(["-b", "--factory-startup", "--disable-autoexec", "--python-exit-code",
                     "1", "-P", str(script), "--python-expr", """import bpy, os, sys
from pathlib import Path
target = Path(sys.argv[-1]) / 'back' / 'rock.glb'
assert not target.exists()
obj = next(o for o in bpy.data.objects if o.type == 'MESH')
obj.location.x = 2
bpy.ops.mesh.primitive_cube_add()
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
original = target.read_bytes()
obj.location.x = 5
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.environ['HOME'], 'copy.blend'))
assert target.read_bytes() == original
""", "--", str(path)])
        doc = glb_document(path / "back" / "rock.glb")
        self.assertEqual(len(doc["meshes"]), 1)
        self.assertEqual(doc["nodes"][0]["translation"][0], 2)

    def test_local_folder(self):
        (self.root / "second.glb").write_bytes(self.model)
        command = ["-b", "--factory-startup", "--disable-autoexec", "--python-exit-code",
                   "1", "-P", str(SCRIPTS / "folder.py"), "--", "lighten_model", str(self.root)]
        self.launch(command)
        copies = list(self.root.glob("converted-*/*.glb"))
        self.assertEqual(len(copies), 2)
        for path in copies:
            self.assertEqual((self.root / path.name).read_bytes(), self.model)
            self.assertNotEqual(path.read_bytes(), self.model)
        if os.name == "posix":
            (self.root / "link.glb").symlink_to(self.root / "second.glb")
            self.launch(command, success=False)
            self.assertEqual(len(list(self.root.glob("converted-*"))), 1)


if __name__ == "__main__":
    unittest.main()
