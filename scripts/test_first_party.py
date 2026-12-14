import tempfile
import unittest
from pathlib import Path
from shutil import copytree

from catalog import ROOT, build
import first_party


class FirstParty(unittest.TestCase):
    def test_all_plugin_skills_are_discoverable(self):
        self.assertEqual(first_party.check(), 8)
        listed = {s["id"] for s in build()["skills"]}
        self.assertTrue(first_party.EXPECTED <= listed)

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
