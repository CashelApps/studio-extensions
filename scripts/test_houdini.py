"""Exercise the job script with small real GLBs and a stand-in for SideFX's hou."""

from hashlib import sha256
import json
import os
from pathlib import Path
import runpy
import struct
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[1] / "first-party" / "houdini-bridge"
MAIN = runpy.run_path(str(ROOT / "houdini/runner.py"))["main"]


def triangle(height=1, **extra):
    vertices = struct.pack("<9f", 0, 0, 0, 1, 0, 0, 0, height, 0)
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0}], "meshes": [{"primitives": [{"attributes": {"POSITION": 0}}]}],
        "buffers": [{"byteLength": len(vertices)}], "bufferViews": [{"buffer": 0, "byteLength": len(vertices)}],
        "accessors": [{"bufferView": 0, "componentType": 5126, "type": "VEC3", "count": 3,
                       "min": [0, 0, 0], "max": [1, height, 0]}],
    }
    doc.update(extra)
    data = json.dumps(doc).encode()
    data += b" " * (-len(data) % 4)
    head = struct.pack("<4sIII4s", b"glTF", 2, 28 + len(data) + len(vertices), len(data), b"JSON")
    return head + data + struct.pack("<I4s", len(vertices), b"BIN\0") + vertices


def slider(name, kind, choices=()):
    parm = Mock()
    parm.name.return_value = name
    parm.isLocked.return_value = parm.isHidden.return_value = parm.isDisabled.return_value = False
    parm.isMultiParmInstance.return_value = False
    parm.keyframes.return_value = ()
    template = parm.parmTemplate.return_value
    template.type.return_value = kind
    template.isHidden.return_value = False
    template.numComponents.return_value = 1
    template.itemGeneratorScript.return_value = template.scriptCallback.return_value = ""
    template.menuItems.return_value = choices
    template.minValue.return_value = 1
    template.maxValue.return_value = 24
    return parm


class Houdini(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.library = self.root / "Cashel Houdini"
        self.library.mkdir()
        self.trust("tower.hda")
        self.sequence = 0
        self.job = {
            "layout": 1, "plugin": "cashel.houdini-bridge", "game": "city", "way": "job",
            "objects": [{"kind": "model", "link": "city/tower", "asset": "tower",
                         "file": "out/tower.glb", "back": "back/tower.glb"}],
        }
        self.source = triangle()
        hou = self.hou = Mock()
        hou.applicationVersion.return_value = (20, 5, 400)
        hou.licenseCategory.return_value = hou.licenseCategoryType.Commercial
        self.kind = hou.nodeType.return_value
        self.kind.minNumInputs.return_value = 0
        self.kind.maxNumInputs.return_value = 1
        self.definition = self.kind.definition.return_value
        self.definition.nodeTypeCategory.return_value = hou.sopNodeTypeCategory.return_value
        self.definition.nodeTypeName.return_value = "town::tower::1.0"
        hou.hda.definitionsInFile.return_value = [self.definition]
        self.geo = hou.node.return_value.createNode.return_value
        self.reader, self.generator, self.writer = Mock(), Mock(), Mock()
        self.geo.createNode.side_effect = self.create_node
        self.generator.parent.return_value = self.geo
        for node in self.reader, self.generator, self.writer:
            node.errors.return_value = ()
            node.geometry.return_value.primCount.return_value = 1
        self.writer.parm.return_value.pressButton.side_effect = self.export
        types = hou.parmTemplateType
        self.floors = slider("floors", types.Int)
        self.width = slider("width", types.Float)
        self.material = slider("surface", types.Menu, ("glass", "brick"))
        self.toggle = slider("broken", types.Toggle)
        self.parms = [self.floors, self.width, self.material, self.toggle]
        self.generator.parms.return_value = self.parms

    def trust(self, name):
        data = b"stand-in"
        (self.library / name).write_bytes(data)
        (self.library / (name + ".sha256")).write_text(sha256(data).hexdigest() + "  " + name)

    def create_node(self, name, **kwargs):
        return {"town::tower::1.0": self.generator, "gltf": self.reader, "rop_gltf": self.writer}[name]

    def export(self):
        path = self.writer.parm.return_value.set.call_args.args[0]
        floors = self.floors.set.call_args.args[0] if self.floors.set.called else 1
        Path(path).write_bytes(triangle(floors))

    def call(self, tool="run_hda", *, fail=False, suffix=".hda", **arguments):
        self.sequence += 1
        folder = self.root / "jobs" / f"{self.sequence:024x}"
        (folder / "out").mkdir(parents=True)
        (folder / "back").mkdir()
        self.output = folder / "back/tower.glb"
        self.copy = folder / ("generator" + suffix)
        self.definition.libraryFilePath.return_value = str(self.copy)
        self.job.update(job=folder.name, tool=tool, arguments=arguments)
        (folder / "out/tower.glb").write_bytes(self.source)
        (folder / "job.json").write_text(json.dumps(self.job))
        with patch.object(Path, "home", return_value=self.root), patch.dict(sys.modules, {"hou": self.hou}), \
                patch.dict(os.environ, CASHEL_BRIDGE_JOB=str(folder)), patch.object(sys, "argv", ["job", str(folder)]):
            status = MAIN()
        report = json.loads((folder / "said.json").read_text())
        self.assertNotIn(str(self.root), str(report))
        self.assertEqual(status, int(fail), report)
        if fail or tool == "inspect_hda":
            self.assertEqual(list((folder / "back").iterdir()), [])
        return report["problem" if fail else "says"]

    def test_round_trip_and_repeat_replace_only_the_chosen_model(self):
        self.call(asset="tower", hda="tower.hda",
                  settings={"floors": 10, "width": 1.5, "surface": "brick", "broken": True})
        self.assertEqual(self.output.read_bytes(), triangle(10))
        self.material.set.assert_called_once_with("brick", follow_parm_reference=False)
        self.toggle.set.assert_called_once_with(1, follow_parm_reference=False)
        self.width.set.assert_called_once_with(1.5, follow_parm_reference=False)
        self.hou.hda.installFile.assert_called_once_with(
            self.copy.as_posix(), change_oplibraries_file=False, force_use_assets=True)
        self.geo.createNode.assert_any_call("town::tower::1.0", exact_type_name=True)
        self.writer.setInput.assert_called_once_with(0, self.generator)
        self.generator.setInput.assert_not_called()
        self.source = self.output.read_bytes()
        self.call(settings={"floors": 8})
        self.assertEqual(self.output.read_bytes(), triangle(8))

    def test_inspection_pages_controls_and_omits_unsafe_ones(self):
        self.parms.extend(slider("detail_" + str(i), self.hou.parmTemplateType.Int) for i in range(60))
        self.parms.append(slider("file", self.hou.parmTemplateType.String))
        self.toggle.parmTemplate().scriptCallback.return_value = "callback"
        self.width.isDisabled.return_value = True
        report = self.call("inspect_hda")
        self.assertIn("floors = integer from 1 to 24", report)
        self.assertIn("surface = one of glass, brick", report)
        for key in ("broken", "width", "file ="):
            self.assertNotIn(key, report)
        self.assertIn("detail_59", self.call("inspect_hda", page=2))
        self.writer.setInput.assert_not_called()

    def test_single_geometry_input_and_rejection_of_impossible_inputs(self):
        self.call(use_input=True)
        self.generator.setInput.assert_called_once_with(0, self.reader)
        self.kind.minNumInputs.return_value = 1
        self.call()
        self.assertEqual(self.generator.setInput.call_count, 2)
        self.call(fail=True, use_input=False)
        self.kind.minNumInputs.return_value = 2
        self.call(fail=True)

    def test_settings_are_validated_together_before_application(self):
        for bad in [{"width": "4"}, {"width": float("nan")}, {"surface": "wood"}, {"broken": 1},
                    {"floors": 1.2}, {"floors": True}, {"floors": 25}, {"../path": 3}, {"script": "x"}]:
            self.call(fail=True, settings={"floors": 4, **bad})
        self.floors.set.assert_not_called()
        self.generator.cook.assert_not_called()

    def test_a_switch_cannot_silently_disable_another_requested_control(self):
        self.width.isDisabled.side_effect = [False, True]
        problem = self.call(fail=True, settings={"broken": True, "width": 1.5})
        self.assertIn("disables", problem)
        self.generator.cook.assert_not_called()

    def test_choose_among_approved_generators_and_refuse_changed_bytes(self):
        self.trust("road.hda")
        self.assertIn("road.hda, tower.hda", self.call("inspect_hda"))
        self.call(fail=True)
        for name in ("../tower.hda", "tower.hdanc", "/bad.hda", "C:\\bad.hda", None):
            self.call(fail=True, hda=name)
        (self.library / "tower.hda").write_bytes(b"changed")
        self.call(fail=True, hda="tower.hda")
        self.hou.hda.installFile.assert_not_called()

    def test_symlink_and_tampered_asset_link_are_refused(self):
        try:
            (self.library / "bad.hda").symlink_to(self.library / "tower.hda")
        except OSError:
            self.skipTest("Links unavailable on this system")
        (self.library / "bad.hda.sha256").write_text(sha256(b"stand-in").hexdigest())
        self.call(fail=True, hda="bad.hda")
        (self.library / "bad.hda").unlink()
        self.job["objects"][0]["back"] = "../wrong.glb"
        self.call(fail=True)
        self.job["objects"][0].update(back="back/tower.glb", link="other/tower")
        self.call(fail=True)
        self.hou.hda.installFile.assert_not_called()

    def test_licence_and_definition_requirements(self):
        self.hou.licenseCategory.return_value = self.hou.licenseCategoryType.Apprentice
        self.assertIn("licence", self.call(fail=True))
        self.trust("tower.hdalc")
        self.hou.licenseCategory.return_value = self.hou.licenseCategoryType.Commercial
        self.call(fail=True, hda="tower.hdalc", suffix=".hdalc")
        self.hou.hda.installFile.assert_not_called()
        self.hou.licenseCategory.return_value = self.hou.licenseCategoryType.Indie
        self.call(hda="tower.hdalc", suffix=".hdalc")
        self.hou.hda.definitionsInFile.return_value = [self.definition, self.definition]
        self.call(fail=True, hda="tower.hda")

    def test_untrusted_or_empty_geometry_never_returns_a_file(self):
        for data in (triangle(images=[{"uri": "file:///bad"}]), triangle(skins=[{}]), triangle()[:-3]):
            self.source = data
            self.call(fail=True)
        self.hou.hda.installFile.assert_not_called()
        self.source = triangle()
        self.generator.errors.return_value = ("Error at /private/file",)
        self.call(fail=True)
        self.writer.setInput.assert_not_called()
        self.generator.errors.return_value = ()
        self.writer.parm.return_value.pressButton.side_effect = None
        self.call(fail=True)
        self.writer.parm.return_value.pressButton.side_effect = lambda: (self.copy.parent / "result.glb").write_bytes(
            triangle(buffers=[{"uri": "texture.bin", "byteLength": 36}]))
        self.call(fail=True)


if __name__ == "__main__":
    unittest.main()
