from hashlib import sha256
import json
import tempfile
import unittest
from pathlib import Path
from shutil import copytree
from zipfile import ZipFile
from zlib import compress, crc32

from catalog import ROOT, build
import first_party


class FirstParty(unittest.TestCase):
    def test_all_plugin_skills_are_discoverable(self):
        self.assertEqual(first_party.check(), len(first_party.EXPECTED))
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
        files.update({"NOTICE": b"test", "docs/REFERENCE.md": b"example",
                      "cashel-credits.json": b"{}", "cashel-fingerprints.json": b"{}"})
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

    def test_pictures_are_plain_small_and_in_their_own_folder(self):
        def part(name, body):
            return len(body).to_bytes(4, "big") + name + body + crc32(name + body).to_bytes(4, "big")
        dot = (b"\x89PNG\r\n\x1a\n" + part(b"IHDR", b"\0\0\0\x01\0\0\0\x01\x08\0\0\0\0")
               + part(b"IDAT", compress(b"\0\0")) + part(b"IEND", b""))
        webp = b"RIFF" + (76).to_bytes(4, "little") + b"WEBPVP8L" + (64).to_bytes(4, "little") + bytes(64)
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch) / "camera-kit"
            copytree(ROOT / "first-party" / "camera-kit", root)
            pictures = {root / "pictures" / "dot.png": dot, root / "pictures" / "dot.webp": webp}
            (root / "pictures").mkdir()
            for path, body in pictures.items():
                path.write_bytes(body)
            (root / first_party.RIGHTS).write_text(json.dumps({
                "sha256:" + sha256(body).hexdigest(): {"licence": "OwnOriginal", "creator": "Cashel"}
                for body in pictures.values()}), encoding="utf-8")
            first_party.inspect_source(root)
            for kept, body in pictures.items():
                note = b"\0\0\0\x02tEXthi\0\0\0\0"
                for wrong in (b"#!/bin/sh", body[:-1], body + b"more", body[:33] + note + body[33:],
                              body + bytes(first_party.PICTURE_BYTES)):
                    with self.subTest(kept=kept.name, size=len(wrong)):
                        kept.write_bytes(wrong)
                        with self.assertRaisesRegex(ValueError, "picture"):
                            first_party.inspect_source(root)
                kept.write_bytes(body)
                stray = root / "studio" / kept.name
                stray.write_bytes(body)
                with self.assertRaisesRegex(ValueError, "unexpected source file"):
                    first_party.inspect_source(root)
                stray.unlink()
            first_party.inspect_source(root)

    def test_preview_pictures_are_small_and_in_their_own_folder(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch) / "camera-kit"
            copytree(ROOT / "first-party" / "camera-kit", root)
            folder = root / "pictures"
            folder.mkdir()
            def webp(size):
                return (b"RIFF" + (size + 12).to_bytes(4, "little") + b"WEBPVP8L"
                        + size.to_bytes(4, "little") + bytes(size))
            good = folder / "look.webp"
            good.write_bytes(webp(64))
            rights = root / first_party.RIGHTS
            digest = "sha256:" + sha256(good.read_bytes()).hexdigest()
            ours = {"licence": "OwnOriginal", "creator": "Cashel"}
            for declared, says in (
                (None, "say who made pictures/look.webp"),
                ({digest: ours, "sha256:" + "0" * 64: ours}, "isn't there"),
                ({digest: ours | {"licence": "CC-BY-4.0"}}, "didn't make"),
            ):
                if declared is not None:
                    rights.write_text(json.dumps(declared), encoding="utf-8")
                with self.subTest(says), self.assertRaisesRegex(ValueError, says):
                    first_party.inspect_source(root)
            rights.write_text(json.dumps({digest: ours}), encoding="utf-8")
            first_party.inspect_source(root)
            for where, body in (
                (good, b"GIF89a"), (good, webp(64) + b"PK"),
                (good, webp(first_party.PICTURE_BYTES)), (folder / "look.png", webp(64)),
                (root / "studio" / "look.webp", webp(64)),
            ):
                with self.subTest(where=where.name, bytes=len(body)):
                    kept = good.read_bytes()
                    where.write_bytes(body)
                    with self.assertRaisesRegex(ValueError, "expected"):
                        first_party.inspect_source(root)
                    where.unlink()
                    good.write_bytes(kept)

    def test_a_window_page_is_kept_in_the_ui_folder_alone(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch) / "camera-kit"
            copytree(ROOT / "first-party" / "camera-kit", root)
            page = root / "ui" / "shape"
            page.mkdir(parents=True)
            for ending in ("html", "css", "js"):
                (page / f"shape.{ending}").write_text("/* a page */\n", encoding="utf-8")
            first_party.inspect_source(root)
            for wrong in ("shape.js", "studio/shape.js", "docs/shape.html", "ui/shape.wasm"):
                extra = root / wrong
                extra.write_text("/* a page */\n", encoding="utf-8")
                with self.subTest(wrong), self.assertRaisesRegex(ValueError, "unexpected source file"):
                    first_party.inspect_source(root)
                extra.unlink()

    def test_notice_and_component_licence_require_review(self):
        for slug in ("blender-bridge", "houdini-bridge", "zbrush-bridge"):
            with self.subTest(slug=slug), tempfile.TemporaryDirectory() as scratch:
                root = Path(scratch) / slug
                copytree(ROOT / "first-party" / slug, root)
                manifest = root / "cashel-plugin.json"
                original = manifest.read_bytes()
                manifest.write_bytes(original.replace(b"Proprietary", b"Other"))
                with self.assertRaisesRegex(ValueError, "licence"):
                    first_party.inspect_source(root)
                manifest.write_bytes(original)
                (root / f"NOTICE-cashel.{slug}.txt").unlink()
                with self.assertRaisesRegex(ValueError, "notice"):
                    first_party.inspect_source(root)
