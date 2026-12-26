"""Tests for the Bridge for Krita scripts.

The first half checks the scripts' own logic with Python alone: the job
checks, the sums on pixels, the settings and the messages. A small
stand-in takes the place of Krita's `krita` module there.

The second half runs the tools in a real Krita, with no window and a home
folder of its own, when its script runner (`kritarunner`) is installed on
this Linux computer. It is skipped anywhere else. Every picture is made by
this file.

Run them from the repository's root with:

    python3 -B -m unittest discover -s first-party/krita-bridge/tests -p 'test_*.py'
"""
import importlib.util
import json
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import types
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(HERE)
SCRIPTS = os.path.join(PLUGIN, "krita")
JOB_ID = "0123456789abcdef01234567"
RUNNER = shutil.which("kritarunner") if sys.platform == "linux" else None


def load():
    """The scripts as modules, with a stand-in for Krita and without
    running any job."""
    standin = types.ModuleType("krita")
    standin.InfoObject = standin.Krita = None
    before = sys.modules.get("krita")
    sys.modules["krita"] = standin
    try:
        found = {}
        for name in ("cashel_job", "tile", "filter", "layers", "animation", "frames"):
            spec = importlib.util.spec_from_file_location(
                name if name == "cashel_job" else "bridge_" + name,
                os.path.join(SCRIPTS, name + ".py"))
            module = importlib.util.module_from_spec(spec)
            if name == "cashel_job":
                sys.modules[name] = module
            spec.loader.exec_module(module)
            if name == "cashel_job":
                # Each script ends by running its job.
                module.run = lambda tool, work: None
            found[name] = module
        return found
    finally:
        sys.path[:] = [one for one in sys.path if one != SCRIPTS]
        if before is None:
            del sys.modules["krita"]
        else:
            sys.modules["krita"] = before


def png(path, width, height, pixel):
    """Writes `pixel(x, y)`, four numbers from 0 to 255, as a PNG."""
    rows = b"".join(
        b"\0" + b"".join(bytes(pixel(x, y)) for x in range(width)) for y in range(height))

    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(
            ">I", zlib.crc32(name + data))
    with open(path, "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n" + chunk(
            b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)) + chunk(
                b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def read_png(path):
    """Width, height and rows of (red, green, blue, solid) of an 8-bit PNG."""
    with open(path, "rb") as file:
        data = file.read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    at, packed = 8, b""
    while at < len(data):
        size, name = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if name == b"IHDR":
            width, height, depth, kind, _, _, laced = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and laced == 0 and kind in (2, 6), (depth, laced, kind)
        elif name == b"IDAT":
            packed += body
        at += 12 + size
    parts = 4 if kind == 6 else 3
    raw, long = zlib.decompress(packed), width * parts
    rows, last = [], bytearray(long)
    for y in range(height):
        way = raw[y * (long + 1)]
        line = bytearray(raw[y * (long + 1) + 1:(y + 1) * (long + 1)])
        for i in range(long):
            left = line[i - parts] if i >= parts else 0
            up, corner = last[i], last[i - parts] if i >= parts else 0
            if way == 4:
                guess = left + up - corner
                far = (abs(guess - left), abs(guess - up), abs(guess - corner))
                add = (left, up, corner)[far.index(min(far))]
            else:
                add = (0, left, up, (left + up) // 2)[way]
            line[i] = (line[i] + add) & 255
        last = line
        rows.append([tuple(line[i:i + parts]) + ((255,) if parts == 3 else ())
                     for i in range(0, long, parts)])
    return width, height, rows


class Folder(unittest.TestCase):
    """A job's folder and the game's work folder, as Studio makes them."""

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.work = os.path.join(self.root, "work", "cashel.krita-bridge", "game1")
        os.makedirs(self.work)
        self.jobs = 0

    def job(self, tool, arguments, pictures, sheets=None, changed=None):
        """Hands off `pictures`, each a path by its asset id. `changed` is
        what the hand-off says otherwise than Studio would."""
        self.jobs += 1
        self.folder = os.path.join(self.root, "jobs%d" % self.jobs, JOB_ID)
        for part in ("out", "back"):
            os.makedirs(os.path.join(self.folder, part))
        objects = []
        for asset, path in pictures.items():
            shutil.copy(path, os.path.join(self.folder, "out", asset + ".png"))
            one = {"asset": asset, "name": asset.replace("_", " ").title(), "kind": "image",
                   "file": "out/%s.png" % asset, "back": "back/%s.png" % asset, "most_side": 4096}
            if asset in (sheets or {}):
                one["sheet"] = "out/%s.json" % asset
                with open(os.path.join(self.folder, one["sheet"]), "w") as file:
                    json.dump(sheets[asset], file)
            objects.append(one)
        told = {"layout": 1, "job": JOB_ID, "plugin": "cashel.krita-bridge", "tool": tool,
                "game": "game1", "way": "job", "arguments": arguments, "objects": objects,
                "work": self.work}
        told.update(changed or {})
        with open(os.path.join(self.folder, "job.json"), "w") as file:
            json.dump(told, file)
        return self.folder

    def back(self, asset):
        return os.path.join(self.folder, "back", asset + ".png")


class Logic(Folder):
    @classmethod
    def setUpClass(cls):
        cls.scripts = load()
        cls.kit = cls.scripts["cashel_job"]

    def setUp(self):
        super().setUp()
        self.stone = os.path.join(self.root, "stone.png")
        png(self.stone, 4, 2, lambda x, y: (x, y, 0, 255))

    def opened(self, *args, **kwargs):
        folder = self.job(*args, **kwargs)
        before = os.environ.get("CASHEL_BRIDGE_JOB")
        os.environ["CASHEL_BRIDGE_JOB"] = folder
        try:
            return self.kit.Job("tile")
        finally:
            if before is None:
                del os.environ["CASHEL_BRIDGE_JOB"]
            else:
                os.environ["CASHEL_BRIDGE_JOB"] = before

    def refused(self, words, call, *args, **kwargs):
        with self.assertRaises(self.kit.Problem) as caught:
            call(*args, **kwargs)
        self.assertIn(words, str(caught.exception))

    def pixels(self, width, height, value):
        data = b"".join(bytes(value(x, y)) for y in range(height) for x in range(width))
        return self.kit.Pixels(data, width, height, 4)

    def test_a_job_is_read_only_as_studio_wrote_it(self):
        job = self.opened("tile", {"blend": 0.2}, {"stone": self.stone})
        self.assertEqual(job.named(None)["asset"], "stone")
        self.assertIsNone(job.named("other"))
        for changed in ({"plugin": "someone.else"}, {"tool": "cut_frames"}, {"layout": 2},
                        {"job": "another"}, {"game": "../up"}, {"way": "open"},
                        {"work": self.root}, {"arguments": []}):
            with self.subTest(changed=changed):
                self.refused(self.kit.INVALID, self.opened, "tile", {}, {"stone": self.stone},
                             changed=changed)
        self.refused("Choose a picture first", self.opened, "tile", {}, {})
        odd = {"asset": "../up", "name": "Up", "kind": "image", "file": "out/../up.png",
               "back": "back/../up.png"}
        self.refused(self.kit.INVALID, self.opened, "tile", {}, {},
                     changed={"objects": [odd]})

    def test_a_link_out_of_the_job_is_refused(self):
        job = self.opened("tile", {}, {"stone": self.stone})
        try:
            os.symlink(self.stone, os.path.join(self.folder, "back", "stone.png"))
        except OSError:
            self.skipTest("this account can't make links")
        self.refused(self.kit.INVALID, job.back, job.named("stone"))

    def test_numbers_are_checked(self):
        job = self.opened("tile", {"a": 3, "b": True, "c": 2.5, "d": "2", "e": 99},
                          {"stone": self.stone})
        self.assertEqual(job.number("a", 1, 0, 10, True), 3)
        self.assertEqual(job.number("none", 7, 0, 10), 7)
        self.refused("a whole number from 0 to 10 for c", job.number, "c", 1, 0, 10, True)
        for key in "bde":
            self.refused("Choose a number from 0 to 10", job.number, key, 1, 0, 10)

    def test_pixels_move_and_repeat_and_are_cut(self):
        picture = self.pixels(3, 2, lambda x, y: (x, y, 0, 255))
        places = lambda one: [tuple(one.data[at:at + 2]) for at in range(0, len(one.data), 4)]
        self.assertEqual(places(picture.rolled(1, 0))[:3], [(2, 0), (0, 0), (1, 0)])
        self.assertEqual(places(picture.rolled(0, 1))[:3], [(0, 1), (1, 1), (2, 1)])
        self.assertEqual(places(picture.part(1, 1, 2, 1)), [(1, 1), (2, 1)])
        around = picture.repeated(4)
        self.assertEqual((around.width, around.height), (11, 10))
        self.assertEqual(places(around), [((x - 4) % 3, (y - 4) % 2)
                                          for y in range(10) for x in range(11)])
        self.assertTrue(picture.solid())
        self.assertFalse(self.pixels(2, 1, lambda x, y: (0, 0, 0, 255 - x)).solid())
        self.refused("could not read the whole picture", self.kit.Pixels, b"123", 1, 1, 4)

    def test_one_picture_is_told_from_another(self):
        one = self.pixels(4, 2, lambda x, y: (x, y, 0, 255))
        self.assertEqual(self.kit.digest(one),
                         self.kit.digest(self.pixels(4, 2, lambda x, y: (x, y, 0, 255))))
        # The same bytes in another shape are another picture.
        self.assertNotEqual(self.kit.digest(one),
                            self.kit.digest(self.kit.Pixels(one.data, 2, 4, 4)))

    def test_a_tile_shows_its_own_other_half_only_at_its_ends(self):
        tile = self.scripts["tile"]
        values = tile.ramp(100, 25)
        self.assertEqual((values[0], values[-1], values[50]), (0, 0, 255))
        self.assertEqual(values, values[::-1])
        self.assertEqual(values[:26], sorted(values[:26]))
        self.assertEqual(tile.seams(self.pixels(8, 8, lambda x, y: (9, 9, 9, 255))), 0)
        self.assertEqual(tile.seams(self.pixels(8, 8, lambda x, y: (10 * x,) * 3 + (255,))), 70)

    def test_a_filter_takes_only_its_own_settings(self):
        job = self.opened("tile", {}, {"stone": self.stone})
        ours = self.scripts["filter"].ours
        self.assertEqual(ours(job, "blur", {"radius": 4}), (
            "gaussian blur", {"lockAspect": True, "horizRadius": 4, "vertRadius": 4},
            ["radius 4"]))
        self.assertEqual(ours(job, "grey", {})[1], {"type": 1})
        self.refused("blur takes radius, not size", ours, job, "blur", {"size": 4})
        self.refused("invert takes no settings, not size", ours, job, "invert", {"size": 4})
        self.refused("a whole number from 2 to 256 for size", ours, job, "pixelate", {"size": 1})

    def test_colours_are_read(self):
        layers = self.scripts["layers"]
        self.assertEqual(layers.filled("#0a0B0c", 2, 1, 4).data, b"\x0c\x0b\x0a\xff" * 2)
        self.assertEqual(layers.filled("#0a0B0c", 1, 1, 8).data, b"\x0c\x0c\x0b\x0b\x0a\x0a\xff\xff")
        for words in ("red", "#abc", "#0a0b0c0d", None, 7):
            self.refused("Write a colour as #", layers.colour, words)

    def test_a_sheet_is_cut_evenly_or_not_at_all(self):
        frames = self.scripts["frames"]
        sheet = self.pixels(20, 12, lambda x, y: (0, 0, 0, 255))
        job = self.opened("tile", {"columns": 2, "rows": 1, "margin": 1, "spacing": 2},
                          {"stone": self.stone})
        self.assertEqual(frames.grid(job, sheet), [(1, 1, 8, 10), (11, 1, 8, 10)])
        job = self.opened("tile", {"columns": 3}, {"stone": self.stone})
        self.refused("doesn't cut evenly into 3 columns and 1 rows", frames.grid, job, sheet)

    def test_the_games_own_frames_stay_inside_the_sheet(self):
        frames = self.scripts["frames"]
        sheet = self.pixels(4, 2, lambda x, y: (0, 0, 0, 255))
        box = lambda **more: {"frames": [{"frame": dict({"x": 2, "y": 0, "w": 2, "h": 2}, **more)}]}
        job = self.opened("tile", {}, {"stone": self.stone}, {"stone": box()})
        self.assertEqual(frames.known(job, job.named(None), sheet), [(2, 0, 2, 2)])
        for wrong in ({"x": 3}, {"y": -1}, {"w": 0}, {"h": 2.5}):
            job = self.opened("tile", {}, {"stone": self.stone}, {"stone": box(**wrong)})
            self.refused(self.kit.INVALID, frames.known, job, job.named(None), sheet)
        job = self.opened("tile", {}, {"stone": self.stone})
        self.refused("The game has no frames for Stone", frames.known, job, job.named(None), sheet)

    def test_drawings_are_laid_out_to_fit(self):
        laid_out = self.scripts["animation"].laid_out
        self.assertEqual(laid_out(9, 32, 32, 4096, None), (3, 3))
        self.assertEqual(laid_out(5, 32, 32, 4096, 5), (5, 1))
        self.assertEqual(laid_out(3, 32, 32, 4096, 8), (3, 1))
        rng = random.Random(3)
        for _ in range(500):
            width, height = rng.randint(1, 900), rng.randint(1, 900)
            count = rng.randint(1, (1000 // width) * (1000 // height))
            columns, rows = laid_out(count, width, height, 1000, None)
            self.assertTrue(columns * rows >= count > columns * (rows - 1))
            self.assertTrue(columns * width <= 1000 and rows * height <= 1000)
        self.refused("don't fit a sheet", laid_out, 9, 32, 600, 1000, 1)

    def test_a_drawing_held_for_frames_is_one_drawing(self):
        animation, shown = self.scripts["animation"], [1, 1, 2, 2, 2, 1]

        class Document:
            def setCurrentTime(self, at):
                self.at = at

            def refreshProjection(self):
                pass

            waitForDone = refreshProjection
            width = height = lambda self: 1
            colorDepth = lambda self: "U8"
            pixelData = lambda self, *_: bytes([shown[self.at], 0, 0, 255])

        found = animation.drawings(Document(), 0, 5, 9)
        self.assertEqual([(one.data[0], held) for one, held in found], [(1, 2), (2, 3), (1, 1)])
        self.refused("at most 2 drawings", animation.drawings, Document(), 0, 5, 2)

    def test_only_a_krita_file_is_read(self):
        chosen = self.scripts["animation"].chosen_file
        for words in (None, "walk.kra", self.stone, "/etc/passwd"):
            self.refused("the full path of the Krita file", chosen, words)
        self.refused("no Krita file at that path", chosen, os.path.join(self.root, "none.kra"))


@unittest.skipUnless(RUNNER, "needs Linux with Krita's script runner, kritarunner, installed")
class RealKrita(Folder):
    # What Studio puts in the runner's folder, in short.
    LOADER = ("import os, runpy, traceback\n"
              "def run(*_):\n"
              "    try:\n"
              "        runpy.run_path(os.environ['CASHEL_BRIDGE_SCRIPT'], run_name='__main__')\n"
              "    except BaseException:\n"
              "        os.write(2, traceback.format_exc().encode())\n"
              "        os._exit(1)\n")

    def setUp(self):
        super().setUp()
        self.home = os.path.join(self.root, "home")
        folder = os.path.join(self.home, ".local", "share", "kritarunner", "pykrita")
        os.makedirs(folder)
        with open(os.path.join(folder, "bridge_test.py"), "w") as file:
            file.write(self.LOADER)

    def picture(self, name, width, height, pixel):
        path = os.path.join(self.root, name + ".png")
        png(path, width, height, pixel)
        return path

    def run_job(self, script, tool, arguments, pictures, sheets=None):
        folder = self.job(tool, arguments, pictures, sheets)
        settings = {key: value for key, value in os.environ.items()
                    if not key.startswith(("XDG_", "PYTHON", "CASHEL_"))}
        settings.update(HOME=self.home, QT_QPA_PLATFORM="offscreen", PYTHONDONTWRITEBYTECODE="1",
                        CASHEL_BRIDGE_JOB=folder, CASHEL_BRIDGE_PLUGIN=PLUGIN,
                        CASHEL_BRIDGE_SCRIPT=os.path.join(SCRIPTS, script + ".py"))
        done = subprocess.run([RUNNER, "-s", "bridge_test", "-f", "run"], env=settings, timeout=180,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        said = os.path.join(folder, "said.json")
        self.assertTrue(done.returncode == 0 and os.path.isfile(said),
                        done.stderr.decode(errors="replace")[-3000:])
        with open(said, encoding="utf-8") as file:
            return json.load(file)

    def test_a_tile_repeats_with_no_seam(self):
        ramp = self.picture("ramp", 64, 48, lambda x, y: (4 * x, 5 * y, 90, 255))
        said = self.run_job("tile", "make_tile", {}, {"ramp": ramp})
        self.assertIn("Ramp now repeats", said["says"])
        width, height, rows = read_png(self.back("ramp"))
        self.assertEqual((width, height), (64, 48))
        far = lambda one, two: max(abs(a - b) for a, b in zip(one, two))
        self.assertLess(max(far(row[0], row[-1]) for row in rows), 24)
        self.assertLess(max(far(one, two) for one, two in zip(rows[0], rows[-1])), 24)
        # Its middle is still the picture itself.
        self.assertLess(far(rows[24][32], (128, 120, 90, 255)), 3)

        hole = self.picture("hole", 16, 16, lambda x, y: (0, 0, 0, 255 if x else 0))
        said = self.run_job("tile", "make_tile", {}, {"hole": hole})
        self.assertIn("see-through parts", said["problem"])
        self.assertFalse(os.path.exists(self.back("hole")))

    def test_a_filter_changes_every_pixel_and_no_size(self):
        flat = self.picture("flat", 20, 10, lambda x, y: (200, 40, 0, 255 if x < 10 else 0))
        self.run_job("filter", "filter_picture", {"filter": "invert"}, {"flat": flat})
        width, height, rows = read_png(self.back("flat"))
        self.assertEqual((width, height, rows[5][3]), (20, 10, (55, 215, 255, 255)))
        self.assertEqual(rows[5][15][3], 0)
        said = self.run_job("filter", "filter_picture", {"filter": "sparkle"}, {"flat": flat})
        self.assertIn("Krita has no filter called sparkle", said["problem"])

    def test_a_flat_height_makes_a_flat_normal_map(self):
        flat = self.picture("flat", 32, 32, lambda x, y: (120, 120, 120, 255))
        self.run_job("filter", "filter_picture", {"filter": "normal_map", "repeats": True},
                     {"flat": flat})
        _, _, rows = read_png(self.back("flat"))
        for pixel in (rows[0][0], rows[16][16], rows[31][31]):
            self.assertTrue(abs(pixel[0] - 128) <= 1 and abs(pixel[1] - 128) <= 1
                            and pixel[2] >= 254, pixel)

    def test_layers_are_kept_until_the_picture_changes(self):
        wall = self.picture("wall", 16, 16, lambda x, y: (200, 200, 200, 255))
        mud = self.picture("mud", 4, 4, lambda x, y: (0, 0, 0, 255))
        both = {"wall": wall, "mud": mud}
        layers = [{"name": "Damp", "colour": "#ff0000", "blend": "multiply"},
                  {"name": "Mud", "asset": "mud", "x": 2, "y": 3}]
        said = self.run_job("layers", "layer_picture", {"asset": "wall", "layers": layers}, both)
        self.assertIn("Damp (multiply, 100%), Mud (normal, 100%)", said["says"])
        _, _, rows = read_png(self.back("wall"))
        self.assertEqual((rows[0][0], rows[3][2], rows[7][6]),
                         ((200, 0, 0, 255), (0, 0, 0, 255), (200, 0, 0, 255)))

        # What came back is what the next call goes on from.
        both["wall"] = self.back("wall")
        layers = [{"name": "Damp", "remove": True}, {"name": "Mud", "x": 10}]
        said = self.run_job("layers", "layer_picture", {"asset": "wall", "layers": layers}, both)
        self.assertNotIn("started again", said["says"])
        _, _, rows = read_png(self.back("wall"))
        self.assertEqual((rows[0][0], rows[3][2], rows[3][10]),
                         ((200, 200, 200, 255), (200, 200, 200, 255), (0, 0, 0, 255)))

        both["wall"] = wall
        layers = [{"name": "Damp", "colour": "#00ff00", "opacity": 0.5}]
        said = self.run_job("layers", "layer_picture", {"asset": "wall", "layers": layers}, both)
        self.assertIn("started again", said["says"])
        _, _, rows = read_png(self.back("wall"))
        self.assertTrue(abs(rows[3][10][1] - 228) <= 1 and abs(rows[3][10][0] - 100) <= 1)

    def test_frames_are_cut_by_a_grid_or_as_the_game_has_them(self):
        sheet = self.picture("sheet", 30, 10, lambda x, y: (x // 10 * 100, y, 0, 255))
        small = self.picture("small", 2, 2, lambda x, y: (9, 9, 9, 255))
        three = {"sheet": sheet, "one": small, "two": small}
        said = self.run_job("frames", "cut_frames", {
            "asset": "sheet", "assets": ["one", "two"], "columns": 3, "frames": [2, 0]}, three)
        self.assertIn("One is frame 2 (10 x 10 pixels)", said["says"])
        width, height, rows = read_png(self.back("one"))
        self.assertEqual((width, height, rows[4][5]), (10, 10, (200, 4, 0, 255)))
        self.assertEqual(read_png(self.back("two"))[2][0][0], (0, 0, 0, 255))
        self.assertFalse(os.path.exists(self.back("sheet")))

        frames = {"frames": [{"frame": {"x": 10, "y": 2, "w": 5, "h": 3}}]}
        self.run_job("frames", "cut_frames", {"asset": "sheet", "assets": ["one"]}, three,
                     {"sheet": frames})
        width, height, rows = read_png(self.back("one"))
        self.assertEqual((width, height, rows[0][0]), (5, 3, (100, 2, 0, 255)))


if __name__ == "__main__":
    unittest.main()
