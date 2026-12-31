from hashlib import sha256
import json
import tempfile
import unittest
from pathlib import Path
from shutil import copytree, which
import subprocess
from unittest.mock import patch
from zipfile import ZipFile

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

    def test_a_bridge_shows_its_apps_logo_and_says_whose_it_is(self):
        with tempfile.TemporaryDirectory() as scratch:
            base = Path(scratch) / "krita-bridge"
            def again():
                copytree(ROOT / "first-party" / "krita-bridge", base, dirs_exist_ok=True)
            again()
            first_party.inspect_source(base)
            picture = base / "pictures" / "logo.png"
            good = picture.read_bytes()
            wide = good[:16] + (512).to_bytes(4, "big") + good[20:]
            for bad in (b"<svg/>", wide, good + b"\0" * 512 * 1024):
                picture.write_bytes(bad)
                with self.assertRaisesRegex(ValueError, "logo|square PNG"):
                    first_party.inspect_source(base)
            again()
            (base / "pictures" / "other.png").write_bytes(good)
            with self.assertRaisesRegex(ValueError, "unexpected source file"):
                first_party.inspect_source(base)
            (base / "pictures" / "other.png").unlink()
            (base / "cashel-rights.json").write_text("{}\n")
            with self.assertRaisesRegex(ValueError, "the logo's licence"):
                first_party.inspect_source(base)
            again()
            notice = base / "NOTICE-cashel.krita-bridge.txt"
            text = notice.read_text(encoding="utf-8").split("The logo\n")[0].encode()
            notice.write_bytes(text)
            with patch.dict(first_party.NOTICES, {"krita-bridge": sha256(text).hexdigest()}), \
                    self.assertRaisesRegex(ValueError, "name the logo in the notice"):
                first_party.inspect_source(base)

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
        for slug in ("blender-bridge", "houdini-bridge", "krita-bridge", "zbrush-bridge"):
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

    def test_level_bridges_open_only_the_level_and_run_only_their_own_script(self):
        tiled = ROOT / "first-party" / "tiled-bridge"
        job = json.loads((tiled / "tiled" / "bridge.json").read_text(encoding="utf-8"))
        opened = json.loads((tiled / "tiled" / "open.json").read_text(encoding="utf-8"))
        self.assertEqual(job["job"], ["--evaluate", "${script}", "${job}"])
        self.assertEqual((job["script"], job["sends"], job["brings"]), ("js", ["tmx", "tmj"], ["tmx", "tmj"]))
        self.assertNotIn("open", job)
        self.assertEqual(opened["open"], ["${file}"])
        self.assertTrue({"job", "script"}.isdisjoint(opened))
        self.assertEqual(job["find"], opened["find"])
        ldtk = ROOT / "first-party" / "ldtk-bridge"
        adapter = json.loads((ldtk / "ldtk" / "bridge.json").read_text(encoding="utf-8"))
        self.assertEqual(adapter["open"], ["${file}"])
        self.assertTrue({"job", "script"}.isdisjoint(adapter))
        self.assertEqual((adapter["sends"], adapter["brings"]), (["ldtk"], ["ldtk"]))
        self.assertEqual([p.name for p in ldtk.rglob("*") if p.suffix in {".js", ".lua", ".py"}], [])
        for adapter in (job, opened, adapter):
            for places in adapter["find"].values():
                for place in places:
                    self.assertNotIn("..", place)
                    self.assertFalse(place.startswith(("~/Downloads", "~/Desktop")), place)
        for slug, app in (("tiled-bridge", "Tiled"), ("ldtk-bridge", "LDtk")):
            manifest = json.loads((ROOT / "first-party" / slug / "cashel-plugin.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest["name"], f"Bridge for {app}")
            notice = (ROOT / "first-party" / slug / f"NOTICE-cashel.{slug}.txt").read_text(encoding="utf-8")
            self.assertIn(f"Cashel does not make, endorse or support {app}", notice)
            tools = {p["id"]: p for p in manifest["studio_parts"] if p["kind"] == "tool"}
            for tool in tools.values():
                self.assertEqual(tool["runs"], "bridge")
                if tool.get("app") == "open":
                    self.assertNotIn("script", tool)
        self.assertEqual(manifest_bridges(tiled), {"edit_in_tiled": "tiled-open", "change_level_in_tiled": "tiled"})

    def test_level_bridges_hold_to_studios_level_folder_limits_and_name_its_words(self):
        # Studio sends and brings back a level's folder of at most 128 files,
        # each at most 16 parts deep (its folders and itself), and 64 MB. The
        # Tiled job script refuses a folder past the first two before it
        # changes anything, and the pages say what a person can meet.
        script = (ROOT / "first-party" / "tiled-bridge" / "tiled" / "change.js").read_text(encoding="utf-8")
        self.assertIn("const MOST_FILES = 128;\n", script)
        self.assertIn("const MOST_DEPTH = 16;\n", script)
        for slug in ("tiled-bridge", "ldtk-bridge"):
            plugin = ROOT / "first-party" / slug
            for page in (plugin / "docs" / "edit.md", plugin / "skills" / slug / "SKILL.md"):
                text = page.read_text(encoding="utf-8")
                self.assertIn("128 files and 64 MB", text, page)
                # Every word Studio reads as a start point, and the plain
                # words that a checkpoint or respawn point is not one.
                for word in ("Start", "Spawn", "Player", "PlayerStart", "PlayerSpawn", "SpawnPoint", "StartPoint"):
                    self.assertIn(f"`{word}`", text, (page, word))
                self.assertIn("checkpoint or respawn", text, page)
                for word in ("Solid", "Collision", "Collider", "Wall", "Blocked"):
                    self.assertIn(f"`{word}`", text, (page, word))


def manifest_bridges(plugin):
    manifest = json.loads((plugin / "cashel-plugin.json").read_text(encoding="utf-8"))
    return {p["id"]: p.get("bridge") for p in manifest["studio_parts"] if p["kind"] == "tool"}


@unittest.skipUnless(which("node"), "Node runs the Tiled job script against a stand-in for Tiled")
class TiledJob(unittest.TestCase):
    """The Tiled Bridge job script, run against scripts/tiled_job_check.mjs."""

    JOB = "0123456789abcdef01234567"

    def run_job(self, changes, level="maps/level.tmj", edit=None, more=None):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        folder = Path(scratch.name) / "jobs" / self.JOB
        out = folder / "out" / "level"
        (out / "maps").mkdir(parents=True)
        (out / "tiles").mkdir()
        (out / "tiles" / "ground.tsj").write_text("{}", encoding="utf-8")
        (out / "tiles" / "ground.png").write_bytes(b"png")
        (out / "maps" / ".backup.tmj").write_text("{}", encoding="utf-8")
        (out / "maps" / "notes.txt").write_text("not a level file", encoding="utf-8")
        mapped = {"width": 4, "height": 3, "tileWidth": 16, "tileHeight": 16,
                  "tilesets": [{"name": "ground", "tileCount": 8}],
                  "layers": [{"type": "tiles", "name": "Ground", "cells": [[-1] * 4 for _ in range(3)]},
                             {"type": "objects", "name": "Objects",
                              "objects": [{"name": "Coin", "x": 16, "y": 16}]}]}
        if more:
            more(mapped)
        (out / "maps" / "level.tmj").write_text(json.dumps(mapped), encoding="utf-8")
        job = {"layout": 1, "job": self.JOB, "plugin": "cashel.tiled-bridge", "tool": "change_level_in_tiled",
               "game": "game1", "app": {"name": "Tiled"}, "way": "job",
               "arguments": {"changes": changes}, "work": str(Path(scratch.name) / "work"),
               "objects": [{"link": "game1/level", "asset": "level", "name": "Level 1", "kind": "level",
                            "file": f"out/level/{level}", "back": f"back/level/{level}"}]}
        if edit:
            edit(job)
        (folder / "job.json").write_text(json.dumps(job), encoding="utf-8")
        script = ROOT / "first-party" / "tiled-bridge" / "tiled" / "change.js"
        ran = subprocess.run(["node", str(ROOT / "scripts" / "tiled_job_check.mjs"), str(script), str(folder)],
                             capture_output=True, text=True, timeout=60)
        said = folder / "said.json"
        return ran, (json.loads(said.read_text(encoding="utf-8")) if said.exists() else None), folder / "back" / "level"

    def test_changes_are_made_in_tiled_and_the_level_folder_comes_back(self):
        ran, said, back = self.run_job([
            {"do": "set_tiles", "layer": "Ground", "x": 0, "y": 2, "rows": [[1, 2, -1, 3]]},
            {"do": "fill", "layer": "Ground", "x": 1, "y": 0, "width": 2, "height": 1, "tile": 5},
            {"do": "add_object", "layer": "Objects", "name": "Start", "class": "Spawn", "x": 1, "y": 1.5},
            {"do": "move_object", "layer": "Objects", "name": "Coin", "x": 3, "y": 0},
            {"do": "set_property", "layer": "Objects", "name": "Coin", "properties": {"value": 5}},
            {"do": "add_layer", "layer": "Decor", "kind": "tiles"},
            {"do": "resize", "width": 5, "height": 3},
        ])
        self.assertEqual(ran.returncode, 0, ran.stderr)
        self.assertTrue(said["says"].startswith("Level 1: set 4 cells on Ground; filled 2 cells"), said)
        level = json.loads((back / "maps" / "level.tmj").read_text(encoding="utf-8"))
        ground = level["layers"][0]["cells"]
        self.assertEqual(ground, [[-1, 5, 5, -1, -1], [-1, -1, -1, -1, -1], [1, 2, -1, 3, -1]])
        objects = {o["name"]: o for o in level["layers"][1]["objects"]}
        self.assertEqual((objects["Start"]["x"], objects["Start"]["y"], objects["Start"]["className"]), (16, 24, "Spawn"))
        self.assertEqual((objects["Coin"]["x"], objects["Coin"]["properties"]), (48, {"value": 5}))
        self.assertEqual([layer["name"] for layer in level["layers"]], ["Ground", "Objects", "Decor"])
        self.assertTrue((back / "tiles" / "ground.tsj").is_file() and (back / "tiles" / "ground.png").is_file())
        self.assertFalse((back / "maps" / ".backup.tmj").exists() or (back / "maps" / "notes.txt").exists())

    def test_a_resize_moves_what_is_there_and_drops_what_falls_outside(self):
        def more(mapped):
            mapped["layers"][0]["cells"] = [[0, 1, 2, 3], [4, 5, 6, 7], [-1] * 4]
            mapped["layers"][1]["objects"] += [
                {"name": "Edge", "x": 40, "y": 0, "width": 16, "height": 16},
                {"name": "Out", "x": 0, "y": 0, "width": 8, "height": 8},
                # Turned a quarter, so it reaches back into the map.
                {"name": "Turned", "x": 60, "y": 20, "width": 4, "height": 32, "rotation": 90},
                {"name": "Shape", "x": 70, "y": 20, "polygon": [{"x": 0, "y": 0}, {"x": -40, "y": 0}, {"x": 0, "y": 9}]},
                # A tile reaches up from its place: this one ends above the map.
                {"name": "Tile", "x": 20, "y": -1, "width": 16, "height": 16, "tile": {"id": 1}},
            ]
            mapped["layers"].append({"type": "image", "name": "Sky", "offset": {"x": 5, "y": 6}})
        ran, said, back = self.run_job(
            [{"do": "resize", "width": 2, "height": 2, "x": -1, "y": 0}], more=more)
        self.assertEqual(ran.returncode, 0, ran.stderr)
        self.assertEqual(said["says"], "Level 1: resized the level to 2 by 2 cells and removed 2 objects outside it.")
        level = json.loads((back / "maps" / "level.tmj").read_text(encoding="utf-8"))
        self.assertEqual((level["width"], level["height"]), (2, 2))
        self.assertEqual(level["layers"][0]["cells"], [[1, 2], [5, 6]])
        self.assertEqual([(o["name"], o["x"], o["y"]) for o in level["layers"][1]["objects"]],
                         [("Coin", 0, 16), ("Edge", 24, 0), ("Turned", 44, 20), ("Shape", 54, 20)])
        self.assertEqual(level["layers"][2]["offset"], {"x": -11, "y": 6})

    def test_a_job_that_is_not_its_own_or_escapes_the_level_folder_changes_nothing(self):
        cases = {
            "another plugin's job": lambda job: job.update(plugin="cashel.other"),
            "two levels": lambda job: job["objects"].append(dict(job["objects"][0])),
            "a level up a folder": lambda job: job["objects"][0].update(
                file="out/level/../level.tmj", back="back/level/../level.tmj"),
            "a hidden level": lambda job: job["objects"][0].update(
                file="out/level/.level.tmj", back="back/level/.level.tmj"),
            "a back outside its asset": lambda job: job["objects"][0].update(back="back/other/maps/level.tmj"),
            "an LDtk project": lambda job: job["objects"][0].update(
                file="out/level/maps/level.ldtk", back="back/level/maps/level.ldtk"),
        }
        for name, edit in cases.items():
            with self.subTest(name):
                ran, said, back = self.run_job([{"do": "add_layer", "layer": "New", "kind": "objects"}], edit=edit)
                self.assertNotEqual(ran.returncode, 0)
                self.assertIn("problem", said)
                self.assertFalse(back.exists())

    def test_changes_are_capped_and_a_bad_change_saves_nothing(self):
        fill = {"do": "fill", "layer": "Ground", "x": 0, "y": 0, "width": 1, "height": 1, "tile": 1}
        ran, said, _ = self.run_job([fill] * 256)
        self.assertEqual(ran.returncode, 0, ran.stderr)
        for changes, words in (
            ([fill] * 257, "List 1 to 256 changes"),
            ([], "List 1 to 256 changes"),
            ([{"do": "delete_everything"}], "Each change says what to do"),
            ([dict(fill, width=4097)], "width must be a whole number"),
            ([dict(fill, width=4, height=4)], "fall outside Ground"),
            ([dict(fill, tile=8)], "ground has no tile 8"),
            ([dict(fill, layer="Missing")], "no layer named Missing"),
            ([fill, {"do": "remove_object", "layer": "Objects", "name": "Nobody"}], "no object named Nobody"),
            ([{"do": "resize", "width": 4096, "height": 4096}], "at most 262,144 cells"),
        ):
            with self.subTest(words):
                ran, said, back = self.run_job(changes)
                self.assertNotEqual(ran.returncode, 0)
                self.assertIn(words, said["problem"])
                if back.exists():
                    level = json.loads((back / "maps" / "level.tmj").read_text(encoding="utf-8"))
                    self.assertEqual(level["layers"][0]["cells"][0][0], -1)
