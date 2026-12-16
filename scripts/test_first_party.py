from hashlib import sha256
import json
import tempfile
import unittest
from pathlib import Path
from shutil import copytree
from zipfile import ZipFile

from catalog import ROOT, build
import first_party


class FirstParty(unittest.TestCase):
    def test_all_plugin_skills_are_discoverable(self):
        self.assertEqual(first_party.check(), 9)
        listed = {s["id"] for s in build()["skills"]}
        self.assertTrue(first_party.EXPECTED <= listed)

    def test_toon_looks_bundled_shaders_match_the_editable_files(self):
        plugin = ROOT / "first-party" / "toon-looks"
        module = (plugin / "studio" / "shaders.luau").read_text(encoding="utf-8")
        for part in ("cel", "ink", "steps", "halftone", "hatch"):
            source = (plugin / "game" / "shaders" / f"{part}.glsl").read_text(encoding="utf-8")
            self.assertNotIn("]==]", source)
            self.assertEqual(module.count(f"\t{part} = [==[{source}]==],\n"), 1)

    def test_drift_is_detected_and_can_be_repaired(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            copytree(ROOT / "first-party", root / "first-party")
            (root / "skills").mkdir()
            first_party.check(root, sync=True)
            skill = root / "skills" / "toon-looks" / "SKILL.md"
            skill.write_text("changed", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "skill differs"):
                first_party.check(root)
            first_party.check(root, sync=True)
            first_party.check(root)

    def test_self_consistent_package_must_also_match_reviewed_source(self):
        plugin = ROOT / "first-party" / "camera-kit"
        files = {path.relative_to(plugin).as_posix(): path.read_bytes()
                 for path in plugin.rglob("*") if path.is_file()}
        manifest = json.loads(files["cashel-plugin.json"])
        files.update({"NOTICE": b"test", "docs/REFERENCE.md": b"example"})
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch) / "fixture.zip"
            for change in (False, True):
                if change:
                    files["skills/camera-kit/SKILL.md"] += b"New instructions"
                record = dict(cashel_plugin_files=1, plugin=manifest["id"], version=manifest["version"],
                              files=[dict(file=k, bytes=len(v), sha256="sha256:" + sha256(v).hexdigest())
                                     for k, v in files.items()])
                with ZipFile(path, "w") as archive:
                    archive.writestr("cashel-plugin-files.json", json.dumps(record))
                    for key, body in files.items():
                        archive.writestr(key, body)
                if change:
                    with self.assertRaisesRegex(ValueError, "package differs"):
                        first_party.compare_pack("camera-kit", path)
                else:
                    first_party.compare_pack("camera-kit", path)

    def test_packages_and_unapproved_executables_do_not_belong_in_sources(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch) / "camera-kit"
            copytree(ROOT / "first-party" / "camera-kit", root)
            for filename in ("plugin.cashelplugin", "tool.exe", ".env", "seal.json", "cashel-plugin-files.json"):
                extra = root / filename
                extra.write_bytes(b"{}")
                with self.assertRaises(ValueError):
                    first_party.inspect_source(root)
                extra.unlink()

    def test_notice_and_component_licence_require_review(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch) / "blender-bridge"
            copytree(ROOT / "first-party" / "blender-bridge", root)
            manifest = root / "cashel-plugin.json"
            original = manifest.read_bytes()
            manifest.write_bytes(original.replace(b"Proprietary", b"Other"))
            with self.assertRaisesRegex(ValueError, "licence"):
                first_party.inspect_source(root)
            manifest.write_bytes(original)
            (root / "NOTICE-cashel.blender-bridge.txt").unlink()
            with self.assertRaisesRegex(ValueError, "notice"):
                first_party.inspect_source(root)

    def test_magicavoxel_bridge_only_opens_the_app_on_the_models_file(self):
        plugin = ROOT / "first-party" / "magicavoxel-bridge"
        manifest = json.loads((plugin / "cashel-plugin.json").read_text(encoding="utf-8"))
        adapter = json.loads((plugin / "magicavoxel" / "bridge.json").read_text(encoding="utf-8"))
        # MagicaVoxel runs no scripts: the bridge only opens it on the
        # model's own .vox file, and brings each save of that file back.
        self.assertEqual(adapter["open"], ["${file}"])
        self.assertEqual((adapter["sends"], adapter["brings"]), (["vox"], ["vox"]))
        for key in ("script", "job", "seconds", "version", "least"):
            self.assertNotIn(key, adapter)
        # MagicaVoxel is made for macOS and Windows only.
        self.assertEqual(set(adapter["find"]), {"macos", "windows"})
        # A program is never looked for where downloads land, where any
        # page can leave a file of that name; the person picks one there.
        for path in sum(adapter["find"].values(), []):
            self.assertNotRegex(path.casefold(), r"/(downloads|desktop)/", path)
        tools = [part for part in manifest["studio_parts"] if part["kind"] == "tool"]
        self.assertEqual([(t["runs"], t.get("app"), "script" in t) for t in tools],
                         [("bridge", "open", False)])
        self.assertEqual([p for p in plugin.rglob("*") if p.is_file() and p.suffix not in {".json", ".md", ".txt"}],
                         [], "the plugin holds no scripts or programs")
        notice = (plugin / "NOTICE-cashel.magicavoxel-bridge.txt").read_text(encoding="utf-8")
        self.assertIn("not\nmade, endorsed or supported by MagicaVoxel's maker", notice)
        for page in ("README.md", "docs/index.md"):
            self.assertIn("not made, endorsed or supported by MagicaVoxel's maker",
                          (plugin / page).read_text(encoding="utf-8"))
