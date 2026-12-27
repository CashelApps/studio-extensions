"""Run the Aseprite bridge's scripts against a stand-in for Aseprite's Lua API.

No Aseprite is needed. `aseprite_standin.lua` keeps pictures as lists of
pixel values in files that start with a real PNG header, records the
Aseprite calls the scripts make and reports what each open sprite holds.
It runs in Lua 5.3 or newer, as Aseprite's own scripts do; without a Lua
the tests are skipped and say so.
"""
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from catalog import ROOT

PLUGIN = ROOT / "first-party" / "aseprite-bridge"
SCRIPTS = PLUGIN / "aseprite"
STANDIN = ROOT / "scripts" / "aseprite_standin.lua"
PLUGIN_ID = "cashel.aseprite-bridge"
GAME = "g1"
EDIT, DRAW, SCALE = "0123456789abcdef01234567", "89abcdef0123456789abcdef", "fedcba9876543210fedcba98"


def lua():
    for name in ("lua5.4", "lua5.3", "lua"):
        found = shutil.which(name)
        if found:
            version = subprocess.run([found, "-v"], capture_output=True, text=True)
            if "Lua 5.3" in version.stdout + version.stderr or "Lua 5.4" in version.stdout + version.stderr:
                return found
    return None


LUA = lua()


def rgba(r, g, b, a=255):
    return r | g << 8 | b << 16 | a << 24


CLEAR = 0
INK, LEAF, SKY = rgba(26, 28, 44), rgba(56, 183, 100), rgba(65, 166, 246)


def png(width, height, pixels, mode="rgb", palette=None, transparent=None):
    """A stand-in PNG: a real signature and IHDR, then the stand-in's own JSON."""
    head = (b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR"
            + struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0) + struct.pack(">I", 0))
    body = {"mode": mode, "pixels": pixels}
    if palette is not None:
        body["palette"] = palette
        body["transparent"] = transparent or 0
    return head + b"csDT" + json.dumps(body).encode()


def unpng(path):
    data = Path(path).read_bytes()
    width, height = struct.unpack(">II", data[16:24])
    return width, height, json.loads(data[37:])["pixels"]


def named(path):
    """A saved picture as its frame data names it: its bytes and last 32 bytes."""
    raw = Path(path).read_bytes()
    return {"bytes": len(raw), "ends": raw[-32:].hex()}


def frames_sheet(columns, rows, w, h, colours):
    """A sheet of columns by rows frames of w by h, frame i filled with colours[i]."""
    width, height = columns * w, rows * h
    pixels = [CLEAR] * (width * height)
    for i, colour in enumerate(colours):
        fx, fy = (i % columns) * w, (i // columns) * h
        for y in range(h):
            for x in range(w):
                pixels[(fy + y) * width + fx + x] = colour
    return width, height, pixels


def compact(rects, size, durations=None, tags=(), slices=()):
    """Frame data as the Studio sends it, in its short form."""
    frames = []
    for i, (x, y, w, h) in enumerate(rects):
        frame = {"frame": {"x": x, "y": y, "w": w, "h": h}}
        if durations:
            frame["duration"] = durations[i]
        frames.append(frame)
    meta = {"size": {"w": size[0], "h": size[1]}, "frameTags": list(tags)}
    if slices:
        meta["slices"] = list(slices)
    return {"frames": frames, "meta": meta}


@unittest.skipUnless(LUA, "Lua 5.3 or newer isn't installed, so the Aseprite stand-in can't run")
class AsepriteBridge(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory()
        self.root = Path(self.scratch.name) / "studio"
        self.work = self.root / "work" / PLUGIN_ID / GAME
        self.work.mkdir(parents=True)

    def tearDown(self):
        self.scratch.cleanup()

    def job(self, job_id, tool, way, picture, arguments=None, sheet=None, content="c1", most_side=None):
        folder = self.root / "jobs" / job_id
        (folder / "out").mkdir(parents=True)
        (folder / "back").mkdir()
        (folder / "out" / "hero.png").write_bytes(picture)
        item = {"link": f"{GAME}/hero", "asset": "hero", "name": "Hero", "kind": "image",
                "file": "out/hero.png", "back": "back/hero.png", "content": content}
        if sheet is not None:
            (folder / "out" / "hero.json").write_text(json.dumps(sheet), encoding="utf-8")
            item["sheet"] = "out/hero.json"
        if most_side is not None:
            item["most_side"] = most_side
        (folder / "job.json").write_text(json.dumps({
            "layout": 1, "job": job_id, "plugin": PLUGIN_ID, "tool": tool, "game": GAME,
            "app": {"name": "Aseprite", "version": "1.3.14"}, "way": way,
            "arguments": arguments or {}, "objects": [item], "work": str(self.work)}), encoding="utf-8")
        return folder

    def command(self, script, folder, actions=()):
        report = folder / "report.json"
        env = dict(os.environ, CASHEL_BRIDGE_JOB=str(folder), STANDIN_PARAM_JOB=str(folder))
        args = [LUA, str(STANDIN), str(SCRIPTS), str(SCRIPTS / script), str(report), json.dumps(list(actions))]
        return args, env, report

    def run_script(self, script, folder, actions=()):
        args, env, report = self.command(script, folder, actions)
        done = subprocess.run(args, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(done.returncode, 0, done.stderr)
        return json.loads(report.read_text(encoding="utf-8"))

    def said(self, folder):
        return json.loads((folder / "said.json").read_text(encoding="utf-8"))

    # Edit in Aseprite ---------------------------------------------------

    def walking_sheet(self):
        width, height, pixels = frames_sheet(2, 2, 4, 4, [INK, LEAF, SKY, INK])
        sheet = compact([(0, 0, 4, 4), (4, 0, 4, 4), (0, 4, 4, 4), (4, 4, 4, 4)], (width, height),
                        durations=[100, 150, 200, 250],
                        tags=[{"name": "walk", "from": 0, "to": 1, "direction": "forward", "repeat": "2"},
                              {"name": "idle", "from": 2, "to": 3, "direction": "pingpong"}],
                        slices=[{"name": "hit", "keys": [{"frame": 0, "bounds": {"x": 1, "y": 1, "w": 2, "h": 2},
                                                          "pivot": {"x": 2, "y": 3}}]},
                                {"name": "moving", "keys": [
                                    {"frame": 0, "bounds": {"x": 0, "y": 0, "w": 1, "h": 1}},
                                    {"frame": 2, "bounds": {"x": 1, "y": 1, "w": 1, "h": 1}}]}])
        return png(width, height, pixels), sheet

    def test_a_sheet_with_frame_data_opens_as_its_frames_and_saves_back_with_its_data(self):
        picture, sheet = self.walking_sheet()
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        report = self.run_script("edit.lua", folder, [{"act": "paint", "frame": 2, "x": 0, "y": 0, "value": SKY},
                                                      {"act": "save"}])
        self.assertTrue(report["ran"], report.get("error"))
        self.assertEqual(report["alerts"], [])
        opened = [s for s in report["sprites"] if not s.get("closed")]
        self.assertEqual(len(opened), 1)
        sprite = opened[0]
        self.assertEqual((sprite["width"], sprite["height"]), (4, 4))
        self.assertEqual(sprite["frames"], [100, 150, 200, 250])
        self.assertEqual(sprite["tags"], [
            {"name": "walk", "from": 1, "to": 2, "direction": "forward", "repeat": 2},
            {"name": "idle", "from": 3, "to": 4, "direction": "pingpong", "repeat": 0}])
        self.assertEqual([s["name"] for s in sprite["slices"]], ["hit"])
        self.assertEqual(sprite["shown"][0], [INK] * 16)
        self.assertEqual(sprite["shown"][1], [SKY] + [LEAF] * 15)
        self.assertEqual(sprite["filename"], str(self.work / "hero.aseprite"))
        # The save sent the whole sheet, its data written first, with
        # nothing trimmed or merged, and the slice Aseprite can't keep
        # added back unchanged.
        export = report["exports"][-1]
        self.assertEqual((export["trim"], export["trimSprite"], export["mergeDuplicates"], export["ignoreEmpty"]),
                         (False, False, False, False))
        self.assertEqual((export["listTags"], export["listSlices"], export["listLayers"]), (True, True, False))
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        width, height, pixels = unpng(folder / "back" / "hero.png")
        self.assertEqual((data["meta"]["size"]["w"], data["meta"]["size"]["h"]), (width, height))
        self.assertEqual([f["duration"] for f in data["frames"]], [100, 150, 200, 250])
        self.assertEqual([(t["name"], t["from"], t["to"], t["direction"], t.get("repeat")) for t in data["meta"]["frameTags"]],
                         [("walk", 0, 1, "forward", "2"), ("idle", 2, 3, "pingpong", None)])
        self.assertEqual([s["name"] for s in data["meta"]["slices"]], ["hit", "moving"])
        self.assertEqual(len(data["meta"]["slices"][1]["keys"]), 2)
        self.assertEqual(data["meta"]["picture"], named(folder / "back" / "hero.png"))
        second = data["frames"][1]["frame"]
        self.assertEqual(pixels[second["y"] * width + second["x"]], SKY)
        self.assertEqual(pixels[second["y"] * width + second["x"] + 1], LEAF)
        self.assertFalse(list(folder.glob("saving-*")))

    def test_a_trimmed_frame_opens_in_its_place(self):
        width, height, pixels = frames_sheet(2, 1, 2, 2, [INK, LEAF])
        sheet = compact([(0, 0, 2, 2), (2, 0, 2, 2)], (width, height), durations=[80, 90])
        sheet["frames"][0]["spriteSourceSize"] = {"x": 1, "y": 2, "w": 2, "h": 2}
        sheet["frames"][0]["sourceSize"] = {"w": 4, "h": 4}
        sheet["frames"][1]["spriteSourceSize"] = {"x": 0, "y": 0, "w": 2, "h": 2}
        sheet["frames"][1]["sourceSize"] = {"w": 4, "h": 4}
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(width, height, pixels), sheet=sheet)
        report = self.run_script("edit.lua", folder)
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        self.assertEqual((sprite["width"], sprite["height"]), (4, 4))
        first = sprite["shown"][0]
        self.assertEqual([i for i, v in enumerate(first) if v == INK], [9, 10, 13, 14])
        self.assertEqual([i for i, v in enumerate(sprite["shown"][1]) if v == LEAF], [0, 1, 4, 5])

    def test_frames_of_different_sizes_open_as_one_picture_and_save_flat(self):
        width, height, pixels = frames_sheet(2, 1, 4, 4, [INK, LEAF])
        sheet = compact([(0, 0, 4, 4), (4, 0, 2, 4)], (width, height))
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(width, height, pixels), sheet=sheet)
        report = self.run_script("edit.lua", folder, [{"act": "save"}])
        self.assertEqual(len(report["alerts"]), 1)
        self.assertIn("aren't all one size", report["alerts"][0])
        self.assertIn("the game keeps its animations", report["alerts"][0])
        self.assertTrue((folder / "back" / "hero.png").is_file())
        self.assertFalse((folder / "back" / "hero.json").exists())
        self.assertEqual(unpng(folder / "back" / "hero.png")[:2], (8, 4))

    def test_frame_data_for_another_size_or_outside_the_picture_opens_one_picture(self):
        width, height, pixels = frames_sheet(2, 1, 4, 4, [INK, LEAF])
        for case, sheet in {
            "other size": compact([(0, 0, 4, 4), (4, 0, 4, 4)], (16, 4)),
            "outside": compact([(0, 0, 4, 4), (6, 0, 4, 4)], (8, 4)),
            "sideways": dict(compact([(0, 0, 4, 4), (4, 0, 4, 4)], (8, 4))),
            "too short": compact([(0, 0, 4, 4), (4, 0, 4, 4)], (8, 4), durations=[0, 10]),
        }.items():
            with self.subTest(case):
                if case == "sideways":
                    sheet["frames"][1]["rotated"] = True
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                for kept in self.work.iterdir():
                    kept.unlink()
                folder = self.job(EDIT, "edit_in_aseprite", "open", png(width, height, pixels), sheet=sheet)
                report = self.run_script("edit.lua", folder)
                self.assertTrue(report["ran"], report.get("error"))
                self.assertEqual(len(report["alerts"]), 1)
                self.assertIn("opens as one picture", report["alerts"][0])

    def test_a_single_frame_saves_flat_and_clears_old_frame_data(self):
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(2, 2, [INK] * 4))
        (folder / "back" / "hero.json").write_text("{}", encoding="utf-8")
        self.run_script("edit.lua", folder, [{"act": "paint", "x": 1, "y": 1, "value": LEAF}, {"act": "save"}])
        self.assertFalse((folder / "back" / "hero.json").exists())
        self.assertEqual(unpng(folder / "back" / "hero.png"), (2, 2, [INK, INK, INK, LEAF]))

    def test_frames_and_a_tag_added_to_a_plain_picture_come_back_as_frame_data(self):
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(2, 2, [INK] * 4))
        self.run_script("edit.lua", folder, [{"act": "frames", "count": 2},
                                             {"act": "tag", "name": "blink", "from": 1, "to": 3,
                                              "dir": "PING_PONG_REVERSE", "repeats": 3},
                                             {"act": "save"}])
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        self.assertEqual(len(data["frames"]), 3)
        self.assertEqual(data["meta"]["frameTags"][0]["direction"], "pingpong_reverse")
        self.assertEqual(data["meta"]["frameTags"][0]["repeat"], "3")

    def test_a_repeat_written_with_a_point_counts_when_it_is_whole(self):
        picture, sheet = self.walking_sheet()
        sheet["meta"]["frameTags"] = [
            {"name": "a", "from": 0, "to": 1, "repeat": "3.0"},
            {"name": "b", "from": 0, "to": 1, "repeat": 4.0},
            {"name": "c", "from": 0, "to": 1, "repeat": "2.5"},
            {"name": "d", "from": 0, "to": 1, "repeat": "-1"},
        ]
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        report = self.run_script("edit.lua", folder)
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        self.assertEqual({t["name"]: t["repeat"] for t in sprite["tags"]}, {"a": 3, "b": 4, "c": 0, "d": 0})

    def test_a_sheet_is_laid_out_within_the_most_the_game_keeps(self):
        def frames(count):
            return {"palette": {"k": "#1a1c2c"}, "frames": [{"frame": count, "rows": ["k"]}]}
        cases = {
            "four frames in two columns": (8, 4, (8, 8)),
            "five frames that don't fit": (8, 5, None),
            "five frames with the game's most": (None, 5, (12, 8)),
        }
        for case, (most, count, size) in cases.items():
            with self.subTest(case):
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                folder = self.job(DRAW, "draw_in_aseprite", "job", png(4, 4, [SKY] * 16),
                                  arguments=frames(count), most_side=most)
                report = self.run_script("draw.lua", folder)
                if size:
                    self.assertTrue(report["ran"], report.get("error"))
                    self.assertEqual(report["exports"][-1]["columns"], size[0] // 4)
                    self.assertEqual(unpng(folder / "back" / "hero.png")[:2], size)
                else:
                    self.assertFalse(report["ran"])
                    self.assertEqual(self.said(folder)["problem"], (
                        "Its 5 frames of 4 by 4 pixels don't fit in one sheet of 8 by 8, the most the game "
                        "keeps of this picture. Use fewer or smaller frames."))
                    self.assertEqual(list((folder / "back").iterdir()), [])

    def laid_sheet(self, rects, size):
        """Four frames of 4 by 4 at `rects` in a picture of `size`, frame i filled with its own colour."""
        colours = [INK, LEAF, SKY, INK]
        width, height = size
        pixels = [CLEAR] * (width * height)
        for (fx, fy, _, _), colour in zip(rects, colours):
            for y in range(4):
                for x in range(4):
                    pixels[(fy + y) * width + fx + x] = colour
        return png(width, height, pixels), compact(rects, size, durations=[100] * len(rects),
                                                   tags=[{"name": "spin", "from": 0, "to": 3}])

    def saved_rects(self, folder):
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        return [(f["frame"]["x"], f["frame"]["y"], f["frame"]["w"], f["frame"]["h"]) for f in data["frames"]]

    def test_a_save_keeps_the_sheet_laid_out_as_it_came(self):
        # Other objects in the game may keep their own frame data for the
        # picture, pointing at where its frames are: a save keeps them
        # there while the frames are as many and the same size.
        strip = [(0, 0, 4, 4), (4, 0, 4, 4), (8, 0, 4, 4), (12, 0, 4, 4)]
        column = [(0, 0, 4, 4), (0, 4, 4, 4), (0, 8, 4, 4), (0, 12, 4, 4)]
        by_columns = [(0, 0, 4, 4), (0, 4, 4, 4), (4, 0, 4, 4), (4, 4, 4, 4)]
        cases = {
            "a strip": (strip, (16, 4), ("ROWS", 4, 0)),
            "a column": (column, (4, 16), ("ROWS", 1, 0)),
            "a grid by columns": (by_columns, (8, 8), ("COLUMNS", 0, 2)),
            "a strip with room to its right": (strip, (20, 6), ("ROWS", 4, 0)),
        }
        types = {3: "ROWS", 4: "COLUMNS"}
        for case, (rects, size, laid) in cases.items():
            with self.subTest(case):
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                for kept in self.work.iterdir():
                    kept.unlink()
                picture, sheet = self.laid_sheet(rects, size)
                folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
                report = self.run_script("edit.lua", folder, [{"act": "paint", "frame": 3, "x": 0, "y": 0,
                                                               "value": LEAF}, {"act": "save"}])
                self.assertTrue(report["ran"], report.get("error"))
                self.assertEqual(report["alerts"], [])
                export = report["exports"][-1]
                self.assertEqual((types[export["type"]], export["columns"], export["rows"]), laid)
                self.assertEqual(self.saved_rects(folder), rects)
                width, height, pixels = unpng(folder / "back" / "hero.png")
                x, y, _, _ = rects[2]
                self.assertEqual(pixels[y * width + x], LEAF)
                self.assertEqual(pixels[y * width + x + 1], SKY)

    def test_a_save_lays_the_sheet_out_again_when_its_frames_change(self):
        strip = [(0, 0, 4, 4), (4, 0, 4, 4), (8, 0, 4, 4), (12, 0, 4, 4)]
        picture, sheet = self.laid_sheet(strip, (16, 4))
        # A frame more: five, as near square as fits.
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        self.run_script("edit.lua", folder, [{"act": "frames", "count": 1}, {"act": "save"}])
        self.assertEqual(unpng(folder / "back" / "hero.png")[:2], (12, 8))
        self.assertEqual(self.saved_rects(folder)[:4], [(0, 0, 4, 4), (4, 0, 4, 4), (8, 0, 4, 4), (0, 4, 4, 4)])
        # A layout that no longer fits the most the game keeps.
        shutil.rmtree(self.root / "jobs", ignore_errors=True)
        for kept in self.work.iterdir():
            kept.unlink()
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet, most_side=8)
        report = self.run_script("edit.lua", folder, [{"act": "save"}])
        self.assertEqual(report["alerts"], [])
        self.assertEqual(report["exports"][-1]["columns"], 2)
        self.assertEqual(unpng(folder / "back" / "hero.png")[:2], (8, 8))
        # Trimmed frames, which a save sends whole.
        shutil.rmtree(self.root / "jobs", ignore_errors=True)
        for kept in self.work.iterdir():
            kept.unlink()
        width, height, pixels = frames_sheet(2, 1, 2, 2, [INK, LEAF])
        trimmed = compact([(0, 0, 2, 2), (2, 0, 2, 2)], (width, height))
        for frame in trimmed["frames"]:
            frame["spriteSourceSize"] = {"x": 1, "y": 1, "w": 2, "h": 2}
            frame["sourceSize"] = {"w": 4, "h": 4}
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(width, height, pixels), sheet=trimmed)
        self.run_script("edit.lua", folder, [{"act": "save"}])
        self.assertEqual(self.saved_rects(folder), [(0, 0, 4, 4), (4, 0, 4, 4)])

    def test_the_layered_file_opened_again_keeps_the_sheet_laid_out_as_it_came(self):
        strip = [(0, 0, 4, 4), (4, 0, 4, 4), (8, 0, 4, 4), (12, 0, 4, 4)]
        picture, sheet = self.laid_sheet(strip, (16, 4))
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        self.run_script("edit.lua", folder, [{"act": "save"}])
        shutil.rmtree(self.root / "jobs", ignore_errors=True)
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        report = self.run_script("edit.lua", folder, [{"act": "paint", "frame": 2, "x": 1, "y": 1, "value": SKY},
                                                      {"act": "save"}])
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        self.assertEqual(sprite["filename"], str(self.work / "hero.aseprite"))
        self.assertFalse(list(self.work.glob("hero-previous-*")), "the layered file was opened again")
        self.assertEqual(report["exports"][-1]["columns"], 4)
        self.assertEqual(self.saved_rects(folder), strip)

    def test_drawing_in_the_background_keeps_the_sheet_laid_out_as_it_came(self):
        strip = [(0, 0, 4, 4), (4, 0, 4, 4), (8, 0, 4, 4), (12, 0, 4, 4)]
        picture, sheet = self.laid_sheet(strip, (16, 4))
        drawing = {"asset": "hero", "palette": {"s": "#41a6f6"}, "frames": [{"frame": 2, "rows": ["s"]}]}
        folder = self.job(DRAW, "draw_in_aseprite", "job", picture, arguments=drawing, sheet=sheet)
        report = self.run_script("draw.lua", folder)
        self.assertTrue(report["ran"], report.get("error"))
        self.assertEqual(unpng(folder / "back" / "hero.png")[:2], (16, 4))
        self.assertEqual(self.saved_rects(folder), strip)

    def test_a_save_too_large_for_the_game_says_why_it_wasn_t_sent(self):
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(4, 4, [INK] * 16), most_side=8)
        report = self.run_script("edit.lua", folder, [{"act": "frames", "count": 4}, {"act": "save"}])
        self.assertEqual(report["alerts"], [
            "Your Aseprite file is saved, but Studio didn't receive it. Its 5 frames of 4 by 4 pixels don't fit "
            "in one sheet of 8 by 8, the most the game keeps of this picture. Use fewer or smaller frames."])
        self.assertEqual(list((folder / "back").iterdir()), [])
        self.assertFalse(list(folder.glob("saving-*")))

    def test_the_job_must_name_its_frame_data_where_the_studio_puts_it(self):
        picture, sheet = self.walking_sheet()
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        job = json.loads((folder / "job.json").read_text(encoding="utf-8"))
        job["objects"][0]["sheet"] = "../elsewhere.json"
        (folder / "job.json").write_text(json.dumps(job), encoding="utf-8")
        report = self.run_script("edit.lua", folder)
        self.assertEqual(report["alerts"], ["The picture hand-off is incomplete. Start the tool again from Studio."])
        self.assertEqual(report["timers"], [])

    # Make bigger in Aseprite --------------------------------------------

    def test_scaling_a_sheet_enlarges_its_frame_data_with_it(self):
        picture, sheet = self.walking_sheet()
        folder = self.job(SCALE, "scale_pixel_art", "job", picture, arguments={"times": 3}, sheet=sheet)
        self.run_script("scale.lua", folder)
        said = self.said(folder)
        self.assertEqual(said["says"], "Hero: 8 by 8 pixels to 24 by 24. Its frames were enlarged with it.")
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        self.assertEqual(data["meta"]["size"], {"w": 24, "h": 24})
        self.assertEqual(data["frames"][3]["frame"], {"x": 12, "y": 12, "w": 12, "h": 12})
        self.assertEqual(data["frames"][3]["duration"], 250)
        self.assertEqual(data["meta"]["slices"][0]["keys"][0]["bounds"], {"x": 3, "y": 3, "w": 6, "h": 6})
        self.assertEqual(data["meta"]["slices"][0]["keys"][0]["pivot"], {"x": 6, "y": 9})
        self.assertEqual(data["meta"]["frameTags"][0]["repeat"], "2")
        self.assertEqual(unpng(folder / "back" / "hero.png")[:2], (24, 24))
        self.assertEqual(data["meta"]["picture"], named(folder / "back" / "hero.png"))

    def test_scaling_stops_before_a_picture_larger_than_the_game_keeps(self):
        picture, sheet = self.walking_sheet()
        cases = {
            "past its most size": (16, 3, "Hero would be 24 by 24 pixels, larger than the 16 pixels a side"),
            "at its most size": (16, 2, None),
            "past the game's most": (None, 8, None),
        }
        for case, (most, times, words) in cases.items():
            with self.subTest(case):
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                folder = self.job(SCALE, "scale_pixel_art", "job", picture, arguments={"times": times},
                                  sheet=sheet, most_side=most)
                report = self.run_script("scale.lua", folder)
                if words:
                    self.assertFalse(report["ran"])
                    self.assertIn(words, self.said(folder)["problem"])
                    self.assertEqual(report["sizes"], [])
                    self.assertEqual(list((folder / "back").iterdir()), [])
                else:
                    self.assertTrue(report["ran"], report.get("error"))
        # Without a most size in the job, the most the game keeps: 2,048.
        shutil.rmtree(self.root / "jobs", ignore_errors=True)
        folder = self.job(SCALE, "scale_pixel_art", "job", png(1025, 1, [INK] * 1025))
        report = self.run_script("scale.lua", folder)
        self.assertFalse(report["ran"])
        self.assertIn("2050 by 2 pixels, larger than the 2048 pixels a side", self.said(folder)["problem"])

    def test_scaling_a_plain_picture_sends_no_frame_data(self):
        folder = self.job(SCALE, "scale_pixel_art", "job", png(2, 1, [INK, LEAF]))
        report = self.run_script("scale.lua", folder)
        self.assertEqual(self.said(folder)["says"], "Hero: 2 by 1 pixels to 4 by 2.")
        self.assertEqual(report["sizes"], [{"scale": 2, "method": "nearest", "ui": False}])
        self.assertEqual(unpng(folder / "back" / "hero.png"), (4, 2, [INK, INK, LEAF, LEAF] * 2))
        self.assertFalse((folder / "back" / "hero.json").exists())

    # Draw in Aseprite ---------------------------------------------------

    def slime(self, **more):
        drawing = {"asset": "hero", "palette": {"k": "#1a1c2c", "g": "#38b764"},
                   "frames": [{"frame": 1, "x": 1, "y": 1, "rows": ["kk", "g."], "duration": 150},
                              {"frame": 2, "rows": ["  ", " g"], "duration": 300}],
                   "tags": [{"name": "idle", "from": 1, "to": 2, "direction": "pingpong", "repeat": 2}]}
        drawing.update(more)
        return drawing

    def test_drawing_in_the_background_draws_rows_frames_times_and_tags(self):
        folder = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime())
        report = self.run_script("draw.lua", folder)
        self.assertTrue(report["ran"], report.get("error"))
        self.assertEqual(self.said(folder), {"says": "Hero: drew on 2 frames and tagged idle. It goes straight to the game."})
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        width, height, pixels = unpng(folder / "back" / "hero.png")
        self.assertEqual([f["duration"] for f in data["frames"]], [150, 300])
        self.assertEqual(data["meta"]["frameTags"], [{"name": "idle", "from": 0, "to": 1, "direction": "pingpong",
                                                     "repeat": "2", "color": "#000000ff"}])
        self.assertEqual(data["meta"]["picture"], named(folder / "back" / "hero.png"))

        def frame(i):
            r = data["frames"][i]["frame"]
            return [pixels[(r["y"] + y) * width + r["x"] + x] for y in range(r["h"]) for x in range(r["w"])]
        self.assertEqual(frame(0), [SKY, SKY, SKY, SKY, INK, INK, SKY, LEAF, CLEAR])
        # The new frame starts empty; a space leaves a pixel as it is.
        self.assertEqual(frame(1), [CLEAR, CLEAR, CLEAR, CLEAR, LEAF, CLEAR, CLEAR, CLEAR, CLEAR])

    def test_many_drawings_on_one_frame_make_one_image(self):
        made = {}
        for count in (1, 256):
            shutil.rmtree(self.root / "jobs", ignore_errors=True)
            folder = self.job(DRAW, "draw_in_aseprite", "job", png(16, 16, [SKY] * 256), arguments={
                "palette": {"k": "#1a1c2c"}, "frames": [{"frame": 1, "x": i % 16, "rows": ["k"]} for i in range(count)]})
            report = self.run_script("draw.lua", folder)
            self.assertTrue(report["ran"], report.get("error"))
            made[count] = (report["images"], report["pixels"])
        self.assertEqual(made[256], made[1])
        self.assertEqual(made[1], (1, 256))

    def test_drawing_on_a_sheet_keeps_its_frames_and_adds_to_them(self):
        picture, sheet = self.walking_sheet()
        drawing = {"asset": "hero", "palette": {"s": "#41a6f6"},
                   "frames": [{"frame": 4, "rows": ["s"]}, {"frame": 5, "rows": ["s"], "duration": 40}],
                   "tags": [{"name": "walk", "from": 1, "to": 5}]}
        folder = self.job(DRAW, "draw_in_aseprite", "job", picture, arguments=drawing, sheet=sheet)
        self.run_script("draw.lua", folder)
        data = json.loads((folder / "back" / "hero.json").read_text(encoding="utf-8"))
        self.assertEqual([f["duration"] for f in data["frames"]], [100, 150, 200, 250, 40])
        tags = {t["name"]: (t["from"], t["to"], t.get("repeat")) for t in data["meta"]["frameTags"]}
        self.assertEqual(tags, {"walk": (0, 4, None), "idle": (2, 3, None)})
        self.assertEqual([s["name"] for s in data["meta"]["slices"]], ["hit", "moving"])

    def test_an_indexed_picture_is_drawn_with_its_own_palette(self):
        palette = [[0, 0, 0, 0], [26, 28, 44, 255], [56, 183, 100, 255]]
        picture = png(2, 1, [1, 0], mode="indexed", palette=palette, transparent=0)
        drawing = {"asset": "hero", "palette": {"g": "#38B764"}, "frames": [{"rows": [".g"]}]}
        folder = self.job(DRAW, "draw_in_aseprite", "job", picture, arguments=drawing)
        self.run_script("draw.lua", folder)
        self.assertEqual(unpng(folder / "back" / "hero.png"), (2, 1, [0, 2]))
        shutil.rmtree(folder)
        drawing["palette"] = {"g": "#38b765"}
        folder = self.job(DRAW, "draw_in_aseprite", "job", picture, arguments=drawing)
        self.run_script("draw.lua", folder)
        self.assertIn("#38b765 isn't in it", self.said(folder)["problem"])
        self.assertFalse((folder / "back" / "hero.png").exists())

    def test_a_drawing_is_refused_whole_before_anything_changes(self):
        cases = {
            "past the edge": ({"frames": [{"x": 2, "rows": ["kk"]}]}, "rows run past the 3 by 3 picture"),
            "past the last frame": ({"tags": [{"name": "t", "from": 1, "to": 2}]}, "past the last frame, 1"),
            "unknown letter": ({"frames": [{"rows": ["q"]}]}, "uses \"q\", which isn't in palette"),
            "long key": ({"palette": {"kk": "#000000"}}, "one letter, digit or sign"),
            "dot key": ({"palette": {".": "#000000"}}, "one letter, digit or sign"),
            "bad colour": ({"palette": {"k": "black"}}, "isn't #rrggbb"),
            "frame 0": ({"frames": [{"frame": 0, "rows": ["k"]}]}, "from 1 to 1,024"),
            "frame 1025": ({"frames": [{"frame": 1025, "rows": ["k"]}]}, "from 1 to 1,024"),
            "half a pixel": ({"frames": [{"x": 0.5, "rows": ["k"]}]}, "whole numbers"),
            "no time": ({"frames": [{"rows": ["k"], "duration": 0}]}, "1 to 65,535 milliseconds"),
            "too long": ({"frames": [{"rows": ["k"], "duration": 65536}]}, "1 to 65,535 milliseconds"),
            "backwards tag": ({"tags": [{"name": "t", "from": 2, "to": 1}]}, "to a later one"),
            "sideways tag": ({"tags": [{"name": "t", "from": 1, "to": 1, "direction": "sideways"}]},
                             "forward, reverse, pingpong or pingpong_reverse"),
            "many repeats": ({"tags": [{"name": "t", "from": 1, "to": 1, "repeat": 65536}]}, "0 (for ever) to 65,535"),
            "nameless tag": ({"tags": [{"name": "", "from": 1, "to": 1}]}, "needs a name"),
            "nothing": ({"palette": {"k": "#000000"}, "frames": []}, "Give rows to draw or tags to set."),
            "rows not a list": ({"frames": [{"rows": {"a": "k"}}]}, "a list of at most 256 lines"),
            "save not yes or no": ({"save": "yes"}, "save is true or false."),
        }
        for case, (change, words) in cases.items():
            with self.subTest(case):
                arguments = {"asset": "hero", "palette": {"k": "#000000"}, "frames": [{"rows": ["k"]}]}
                arguments.update(change)
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                folder = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=arguments)
                report = self.run_script("draw.lua", folder)
                self.assertFalse(report["ran"])
                self.assertIn(words, self.said(folder)["problem"])
                self.assertEqual(list((folder / "back").iterdir()), [])

    def test_every_drawing_limit_holds_at_its_edge(self):
        side = 256
        full_row, full_rows = " " * 256, [" " * 256] * 256
        # "k" first, as the drawing below uses it.
        keys = ["k"] + [chr(c) for c in range(33, 127) if chr(c) not in ".k"]
        cases = {
            "64 colours": ({"palette": {k: "#000000" for k in keys[:64]}}, True),
            "65 colours": ({"palette": {k: "#000000" for k in keys[:65]}}, False),
            "256 rows of 256": ({"frames": [{"rows": full_rows}]}, True),
            "257 rows": ({"frames": [{"rows": full_rows + [""]}]}, False),
            "a row of 257": ({"frames": [{"rows": [full_row + " "]}]}, False),
            "262,144 letters": ({"frames": [{"rows": full_rows}] * 4}, True),
            "262,145 letters": ({"frames": [{"rows": full_rows}] * 4 + [{"rows": ["k"]}]}, False),
            "256 drawings": ({"frames": [{"frame": 1, "rows": ["k"]}] * 256}, True),
            "257 drawings": ({"frames": [{"frame": 1, "rows": ["k"]}] * 257}, False),
            "64 tags": ({"tags": [{"name": f"t{i}", "from": 1, "to": 1} for i in range(64)]}, True),
            "65 tags": ({"tags": [{"name": f"t{i}", "from": 1, "to": 1} for i in range(65)]}, False),
            "65,535 repeats": ({"tags": [{"name": "t", "from": 1, "to": 1, "repeat": 65535}]}, True),
            "a 64-letter tag name": ({"tags": [{"name": "n" * 64, "from": 1, "to": 1}]}, True),
            "a 65-letter tag name": ({"tags": [{"name": "n" * 65, "from": 1, "to": 1}]}, False),
        }
        for case, (change, allowed) in cases.items():
            with self.subTest(case):
                arguments = {"asset": "hero", "palette": {"k": "#000000"}, "frames": [{"rows": ["k"]}]}
                arguments.update(change)
                shutil.rmtree(self.root / "jobs", ignore_errors=True)
                folder = self.job(DRAW, "draw_in_aseprite", "job", png(side, side, [SKY] * side * side),
                                  arguments=arguments)
                report = self.run_script("draw.lua", folder)
                self.assertEqual(report["ran"], allowed, self.said(folder))
                self.assertEqual((folder / "back" / "hero.png").is_file(), allowed)

    def open_window(self, picture, sheet=None, until=None, before=()):
        """Edit in Aseprite in its own process, doing `before`, then idling until `until` appears."""
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture, sheet=sheet)
        actions = list(before) + [{"act": "wait", "path": str(until), "seconds": 20}]
        args, env, report = self.command("edit.lua", folder, actions)
        window = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        beat = self.work / "hero.open.json"
        stop = time.monotonic() + 20
        while not beat.exists() and time.monotonic() < stop:
            time.sleep(0.05)
        self.assertTrue(beat.exists(), "the window never said it was open")
        return folder, window, report

    def close_window(self, window, report):
        _, err = window.communicate(timeout=60)
        self.assertEqual(window.returncode, 0, err)
        return json.loads(report.read_text(encoding="utf-8"))

    def test_a_drawing_goes_to_the_open_window_as_one_step_and_waits_for_a_save(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        edit, window, edit_report = self.open_window(png(3, 3, [SKY] * 9), until=answer)
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime())
        self.run_script("draw.lua", draw)
        report = self.close_window(window, edit_report)
        self.assertEqual(self.said(draw), {"says": (
            "Hero: drew on 2 frames and tagged idle in your open Aseprite window, as one step to undo "
            "there. Save there to bring it to the game.")})
        self.assertEqual(report["transactions"], ["Draw from Studio"])
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        self.assertEqual(sprite["frames"], [150, 300])
        self.assertEqual(sprite["shown"][0][4:6], [INK, INK])
        self.assertEqual(sprite["tags"][0]["name"], "idle")
        # Nothing reached the game: the person hasn't saved.
        self.assertEqual(list((edit / "back").iterdir()), [])
        self.assertEqual(list((draw / "back").iterdir()), [])
        self.assertFalse(answer.exists())
        self.assertFalse(list(self.work.glob("hero.draw-*")))

    def test_a_drawing_with_save_saves_the_open_window_and_reaches_the_game(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        edit, window, edit_report = self.open_window(png(3, 3, [SKY] * 9), until=answer)
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9),
                        arguments=self.slime(save=True))
        self.run_script("draw.lua", draw)
        report = self.close_window(window, edit_report)
        self.assertIn("and saved it, which hands it to the game", self.said(draw)["says"])
        self.assertIn(str(self.work / "hero.aseprite"), report["saved"])
        data = json.loads((edit / "back" / "hero.json").read_text(encoding="utf-8"))
        self.assertEqual(len(data["frames"]), 2)
        self.assertTrue((edit / "back" / "hero.png").is_file())

    def test_the_window_refuses_a_drawing_it_cannot_draw_and_says_why(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        edit, window, edit_report = self.open_window(png(3, 3, [SKY] * 9), until=answer)
        # Fits the game's copy, which the drawing job checks, but not the
        # window's picture, which is all the window can know.
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(8, 8, [SKY] * 64),
                        arguments={"palette": {"k": "#000000"}, "frames": [{"x": 4, "rows": ["k"]}]})
        report = self.run_script("draw.lua", draw)
        self.close_window(window, edit_report)
        self.assertFalse(report["ran"])
        self.assertEqual(self.said(draw), {"problem": "Frame 1's rows run past the 3 by 3 picture."})

    def test_a_stale_window_is_passed_by_and_the_drawing_comes_straight_back(self):
        (self.work / "hero.open.json").write_text(json.dumps({"asset": "hero", "job": EDIT,
                                                                "at": int(time.time()) - 180}))
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime())
        self.run_script("draw.lua", draw)
        self.assertIn("It goes straight to the game", self.said(draw)["says"])
        self.assertFalse(list(self.work.glob("hero.draw-*")))

    def test_a_window_held_up_by_a_question_keeps_the_picture_from_changing_under_it(self):
        (self.work / "hero.open.json").write_text(json.dumps({"asset": "hero", "job": EDIT,
                                                                "at": int(time.time()) - 60}))
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime())
        report = self.run_script("draw.lua", draw)
        self.assertFalse(report["ran"])
        self.assertIn("isn't answering, so nothing was drawn", self.said(draw)["problem"])
        self.assertEqual(list((draw / "back").iterdir()), [])

    def test_a_second_window_never_opens_the_same_layered_file(self):
        picture = png(2, 2, [INK] * 4)
        beat = self.work / "hero.open.json"
        kept = self.work / "hero.aseprite"
        kept.write_text("the first window's layers")
        for age, opens in ((0, False), (60, False), (180, True)):
            with self.subTest(age=age):
                beat.write_text(json.dumps({"asset": "hero", "job": DRAW, "at": int(time.time()) - age}))
                folder = self.job(EDIT, "edit_in_aseprite", "open", picture)
                report = self.run_script("edit.lua", folder, [{"act": "save"}] if opens else [])
                refused = any("still open in another Aseprite window" in said for said in report["alerts"])
                self.assertEqual(refused, not opens)
                self.assertEqual((folder / "back" / "hero.png").is_file(), opens)
                if not opens:
                    self.assertEqual(kept.read_text(), "the first window's layers")
                    self.assertEqual(json.loads(beat.read_text())["job"], DRAW)
                shutil.rmtree(self.root / "jobs", ignore_errors=True)

    def test_a_window_that_never_answers_gives_the_drawing_back_and_says_so(self):
        # A fresh sign of life from a window that has stopped reading.
        (self.work / "hero.open.json").write_text(json.dumps({"asset": "hero", "job": EDIT,
                                                                "at": int(time.time()) + 2}))
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime())
        report = self.run_script("draw.lua", draw)
        self.assertFalse(report["ran"])
        self.assertIn("isn't answering, so nothing was drawn", self.said(draw)["problem"])
        self.assertFalse(list(self.work.glob("hero.draw-*")))
        self.assertFalse((draw / "back" / "hero.png").is_file())

    def test_the_window_draws_only_drawings_studio_started_for_its_picture(self):
        gone, scale, other_game, pipe = ("a" * 24, "b" * 24, "c" * 24, "d" * 24)
        picture = png(3, 3, [SKY] * 9)
        # A note with no Studio job behind it, a note for a job that isn't
        # a drawing, a drawing for another game, and a drawing's note that
        # is a pipe, which would never finish reading.
        self.job(scale, "scale_pixel_art", "job", picture, arguments={"times": 2})
        other = self.job(other_game, "draw_in_aseprite", "job", picture, arguments=self.slime())
        job = json.loads((other / "job.json").read_text(encoding="utf-8"))
        job["game"], job["objects"][0]["link"] = "g2", "g2/hero"
        (other / "job.json").write_text(json.dumps(job), encoding="utf-8")
        self.job(pipe, "draw_in_aseprite", "job", picture, arguments=self.slime())
        for rid in (gone, scale, other_game):
            (self.work / f"hero.draw-{rid}.json").write_text(json.dumps({"job": rid, "asset": "hero"}))
        os.mkfifo(self.work / f"hero.draw-{pipe}.json")
        folder = self.job(EDIT, "edit_in_aseprite", "open", picture)
        report = self.run_script("edit.lua", folder, [{"act": "tick", "seconds": 1}])
        self.assertEqual(report["transactions"], [])
        self.assertFalse(list(self.work.glob("hero.draw-*")))
        self.assertFalse((self.work / f"hero.drawn-{gone}.json").exists())

        def problem(rid):
            return json.loads((self.work / f"hero.drawn-{rid}.json").read_text(encoding="utf-8"))["problem"]
        for rid in (scale, other_game):
            self.assertEqual(problem(rid), "The drawing wasn't one Studio started for this picture, so it wasn't drawn.")
        self.assertEqual(problem(pipe), "The drawing's note isn't a plain file, so it wasn't read.")

    def test_the_window_refuses_a_drawing_into_a_copy_saved_elsewhere(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        copy = self.work.parent / "copy.aseprite"
        edit, window, edit_report = self.open_window(png(3, 3, [SKY] * 9), until=answer,
                                                     before=[{"act": "saveas", "path": str(copy)}])
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime(save=True))
        report = self.run_script("draw.lua", draw)
        window_report = self.close_window(window, edit_report)
        self.assertFalse(report["ran"])
        self.assertIn("was saved as a copy somewhere else, so the drawing wasn't drawn", self.said(draw)["problem"])
        self.assertEqual(window_report["transactions"], [])
        self.assertEqual(window_report["saved"][-1], str(copy))
        self.assertEqual(list((edit / "back").iterdir()), [])

    def test_a_drawing_to_save_waits_for_the_person_s_own_unsaved_changes(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        edit, window, edit_report = self.open_window(png(3, 3, [SKY] * 9), until=answer, before=[
            {"act": "paint", "x": 0, "y": 0, "value": INK}])
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(3, 3, [SKY] * 9), arguments=self.slime(save=True))
        report = self.run_script("draw.lua", draw)
        window_report = self.close_window(window, edit_report)
        self.assertFalse(report["ran"])
        self.assertIn("has changes that aren't saved, so the drawing wasn't drawn or saved",
                      self.said(draw)["problem"])
        self.assertEqual(window_report["transactions"], [])
        self.assertEqual(list((edit / "back").iterdir()), [])

    def test_closing_the_picture_ends_the_window_s_sign_of_life(self):
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(2, 2, [INK] * 4))
        (self.work / "hero.draw-notanid.json").write_text("{}")
        report = self.run_script("edit.lua", folder, [{"act": "tick", "seconds": 1}, {"act": "close"}])
        self.assertFalse((self.work / "hero.open.json").exists())
        self.assertEqual(report["timers"], [{"interval": 0.5, "running": False}])
        # A file that isn't a drawing's is left where it is.
        self.assertTrue((self.work / "hero.draw-notanid.json").exists())

    def test_the_window_draws_on_the_layer_the_person_chose_unless_it_is_locked(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(1, 1, [SKY]))
        actions = [{"act": "layer", "editable": False}, {"act": "layer"}, {"act": "choose", "layer": 2},
                   {"act": "wait", "path": str(answer), "seconds": 20}]
        args, env, report_path = self.command("edit.lua", folder, actions)
        window = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        stop = time.monotonic() + 20
        while not (self.work / "hero.open.json").exists() and time.monotonic() < stop:
            time.sleep(0.05)
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(1, 1, [SKY]),
                        arguments={"palette": {"k": "#1a1c2c"}, "frames": [{"rows": ["k"]}]})
        self.run_script("draw.lua", draw)
        report = self.close_window(window, report_path)
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        # Layer 2 is locked, so it went on the top layer the person can draw on.
        self.assertEqual([len(layer["cels"]) for layer in sprite["layers"]], [1, 0, 1])
        self.assertEqual(sprite["shown"][0], [INK])

    def test_the_window_keeps_what_lies_past_the_edges_and_draws_linked_frames_as_one(self):
        answer = self.work / f"hero.drawn-{DRAW}.json"
        folder = self.job(EDIT, "edit_in_aseprite", "open", png(2, 2, [SKY] * 4))
        actions = [{"act": "wide", "value": LEAF}, {"act": "link"},
                   {"act": "wait", "path": str(answer), "seconds": 20}]
        args, env, report_path = self.command("edit.lua", folder, actions)
        window = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        stop = time.monotonic() + 20
        while not (self.work / "hero.open.json").exists() and time.monotonic() < stop:
            time.sleep(0.05)
        draw = self.job(DRAW, "draw_in_aseprite", "job", png(2, 2, [SKY] * 4), arguments={
            "palette": {"k": "#1a1c2c"}, "frames": [{"rows": ["k"]}, {"frame": 2, "x": 1, "y": 1, "rows": ["k"]}]})
        self.run_script("draw.lua", draw)
        self.assertIn("says", self.said(draw))
        report = self.close_window(window, report_path)
        sprite = [s for s in report["sprites"] if not s.get("closed")][0]
        # Both frames show what was drawn on each, inside the picture.
        self.assertEqual(sprite["shown"], [[INK, LEAF, LEAF, INK]] * 2)
        for cel in sprite["layers"][0]["cels"]:
            self.assertEqual((cel["x"], cel["y"], cel["w"], cel["h"]), (-1, -1, 4, 4))
            self.assertEqual(cel["pixels"], [LEAF] * 5 + [INK] + [LEAF] * 4 + [INK] + [LEAF] * 5)


class StandIn(unittest.TestCase):
    def test_the_stand_in_and_the_scripts_are_in_the_plugin(self):
        manifest = json.loads((PLUGIN / "cashel-plugin.json").read_text(encoding="utf-8"))
        scripts = {part["script"] for part in manifest["studio_parts"] if part.get("runs") == "bridge"}
        self.assertEqual(scripts, {"aseprite/edit.lua", "aseprite/scale.lua", "aseprite/draw.lua"})
        # Named for this bridge, so they never meet another script's
        # modules of the same name in Aseprite's one Lua state.
        modules = {"cashel_aseprite_job", "cashel_aseprite_sheet", "cashel_aseprite_drawing"}
        self.assertEqual({p.stem for p in SCRIPTS.glob("*.lua")} - {"edit", "scale", "draw"}, modules)
        # Each script loads its own copy of every module it uses, never
        # one an earlier script left loaded.
        for script in ("edit.lua", "scale.lua", "draw.lua"):
            text = (SCRIPTS / script).read_text(encoding="utf-8")
            cleared = re.search(r'for _, name in ipairs\(\{([^}]*)\}\) do\s+package\.loaded\[name\] = nil', text)
            self.assertTrue(cleared, script)
            used = set(re.findall(r'require "([a-z_]+)"', text))
            self.assertEqual(set(re.findall(r'"([a-z_]+)"', cleared.group(1))), used, script)
            self.assertLess(cleared.start(), text.index("require"), script)
        self.assertTrue(STANDIN.is_file())


if __name__ == "__main__":
    unittest.main()
