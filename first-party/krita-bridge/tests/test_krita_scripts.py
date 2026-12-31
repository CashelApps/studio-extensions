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
import io
import json
import ntpath
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import tracemalloc
import types
import unittest
import warnings
import zipfile
import zlib
from unittest import mock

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
                module.run_job, module.run = module.run, lambda tool, work: None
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


def krita_animation(path, width, height, drawings, held, speed, called="walk"):
    """Writes a Krita file whose one layer shows each of `drawings`, a
    `pixel(x, y)` like a PNG's, for `held` frames at `speed` frames a
    second. The picture fits one of Krita's tiles, 64 pixels a side."""
    assert width <= 64 and height <= 64

    def tile(pixel):
        # Krita keeps blue, green, red, then how solid. The first 0 says
        # that the tile isn't packed.
        data = b"\0" + b"".join(
            bytes([pixel(x, y)[at] for at in (2, 1, 0, 3)] if x < width and y < height else 4)
            for y in range(64) for x in range(64))
        return b"VERSION 2\nTILEWIDTH 64\nTILEHEIGHT 64\nPIXELSIZE 4\nDATA 1\n0,0,LZF,%d\n%s" % (
            len(data), data)
    names = ["layer2" + (".f%d" % at if at else "") for at in range(len(drawings))]
    timing = ('<framerate value="%d" type="value"/><range from="0" type="timerange" to="%d"/>'
              '<currentTime value="0" type="value"/>' % (speed, held * len(drawings) - 1))
    with zipfile.ZipFile(path, "w") as file:
        file.writestr("mimetype", "application/x-krita")
        file.writestr("maindoc.xml", (
            '<?xml version="1.0" encoding="UTF-8"?>'
            "<!DOCTYPE DOC PUBLIC '-//KDE//DTD krita 2.0//EN' "
            "'http://www.calligra.org/DTD/krita-2.0.dtd'>"
            '<DOC xmlns="http://www.calligra.org/DTD/krita" syntaxVersion="2.0" editor="Krita">'
            '<IMAGE x-res="72" y-res="72" profile="sRGB-elle-V2-srgbtrc.icc" name="%s" '
            'mime="application/x-kra" width="%d" height="%d" colorspacename="RGBA"><layers>'
            '<layer name="Walk" nodetype="paintlayer" filename="layer2" x="0" y="0" '
            'keyframes="layer2.keyframes.xml" colorspacename="RGBA" compositeop="normal" '
            'visible="1" opacity="255" intimeline="1"/>'
            "</layers><animation>%s</animation></IMAGE></DOC>") % (called, width, height, timing))
        file.writestr(called + "/animation/index.xml", (
            '<?xml version="1.0" encoding="UTF-8"?>'
            '<animation-metadata xmlns="http://www.calligra.org/DTD/krita">%s'
            "</animation-metadata>") % timing)
        file.writestr(called + "/layers/layer2.keyframes.xml", (
            '<?xml version="1.0" encoding="UTF-8"?>'
            '<keyframes xmlns="http://www.calligra.org/DTD/krita-keyframes">'
            '<channel name="content">%s</channel></keyframes>') % "".join(
                '<keyframe time="%d" frame="%s" color-label="0"><offset x="0" y="0" '
                'type="point"/></keyframe>' % (at * held, name) for at, name in enumerate(names)))
        for name, pixel in zip(names, drawings):
            file.writestr(called + "/layers/" + name, tile(pixel))
            file.writestr(called + "/layers/" + name + ".defaultpixel", bytes(4))


def without_a_word(path):
    """Clears the mark that says a zip's names are UTF-8, as Krita leaves
    it."""
    with open(path, "rb") as file:
        data = bytearray(file.read())
    with zipfile.ZipFile(path) as file:
        starts, at = [one.header_offset for one in file.infolist()], file.start_dir
    for start in starts:
        data[start + 7] &= ~8
        data[at + 9] &= ~8
        at += 46 + sum(struct.unpack("<3H", data[at + 28:at + 34]))
    with open(path, "wb") as file:
        file.write(data)


def two_lists(shown, hidden):
    """One file with the parts of two zips. Python finds those of `shown`,
    and Krita those of `hidden`, by a second list named in the comment."""
    def ending(data):
        at = data.rindex(b"PK\5\6")
        return at, struct.unpack("<4s4H2LH", data[at:at + 22])
    _, (_, _, _, _, count, size, start, _) = ending(hidden)
    body = hidden[:start + size]
    second = struct.pack("<4sQ2H2L4Q", b"PK\6\6", 44, 45, 45, 0, 0, count, count, size, start)
    leads = struct.pack("<4sLQL", b"PK\6\7", 0, len(body), 1)
    at, end = ending(shown)
    return body + second + shown[:at] + struct.pack("<4s4H2LH", *end[:7], len(leads)) + leads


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
        self.own = os.path.join(self.root, "own.kra")

    def chosen(self, words):
        return self.scripts["animation"].chosen_file(words, self.own)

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

    def test_what_goes_wrong_is_said_without_a_folder_of_this_computer(self):
        folder = self.job("tile", {}, {"stone": self.stone})

        def broken(_job):
            raise RuntimeError("cannot read " + self.root)

        def refused(_job):
            self.kit.require(False, "Choose a smaller picture.")
        with mock.patch.dict(os.environ, {"CASHEL_BRIDGE_JOB": folder}):
            for work, said in ((broken, {"problem": self.kit.FAILED}),
                               (refused, {"problem": "Choose a smaller picture."}),
                               (lambda _job: "Done.", {"says": "Done."})):
                self.kit.run_job("tile", work)
                with open(os.path.join(folder, "said.json"), encoding="utf-8") as file:
                    self.assertEqual(json.load(file), said)

    def test_a_damaged_krita_file_is_refused_in_plain_words(self):
        whole = os.path.join(self.root, "whole.kra")
        with zipfile.ZipFile(whole, "w", zipfile.ZIP_DEFLATED) as file:
            file.writestr("maindoc.xml", '<DOC><IMAGE width="8" height="8"/></DOC>' + " " * 4000)
        self.scripts["animation"].all_its_own(whole)
        with open(whole, "rb") as file:
            data = bytearray(file.read())
        at = data.index(b"maindoc.xml") + len("maindoc.xml")
        data[at:at + 6] = b"\xff" * 6
        torn = os.path.join(self.root, "torn.kra")
        with open(torn, "wb") as file:
            file.write(data)
        odd = os.path.join(self.root, "odd.kra")
        with zipfile.ZipFile(odd, "w") as file:
            file.writestr("maindoc.xml", '<?xml version="1.0" encoding="no-such"?><DOC><IMAGE width="8" height="8"/></DOC>')
        for path in (torn, odd):
            with self.subTest(path=os.path.basename(path)):
                self.refused("not a Krita file this can read", self.scripts["animation"].all_its_own, path)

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
        around = picture.repeated(4, 1)
        self.assertEqual((around.width, around.height), (11, 4))
        self.assertEqual(places(around), [((x - 4) % 3, (y - 1) % 2)
                                          for y in range(4) for x in range(11)])
        self.assertEqual(picture.repeated(0, 0).data, picture.data)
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
        values = tile.ramp(100, 0.25)
        self.assertEqual((values[0], values[-1], values[50]), (0, 0, 255))
        self.assertEqual(values, values[::-1])
        self.assertEqual(values[:26], sorted(values[:26]))
        # The other half's own two ends meet in the middle, so none of it
        # shows there however wide the blend.
        for length in (8, 9, 64, 101):
            values = tile.ramp(length, 0.5)
            self.assertEqual((values[0], values[-1]), (0, 0))
            self.assertEqual(values[length // 2 - 1:length // 2 + 1], [255, 255], length)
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

    def with_filters(self, **properties):
        """Has the filter script see a Krita whose filters keep these."""
        made = lambda has: types.SimpleNamespace(
            configuration=lambda: types.SimpleNamespace(properties=lambda: dict(has)))
        app = types.SimpleNamespace(
            filters=lambda: sorted(properties),
            filter=lambda name: made(properties[name]) if name in properties else None)
        before, self.kit.krita = self.kit.krita, lambda: app
        self.addCleanup(setattr, self.kit, "krita", before)

    def test_kritas_own_settings_are_held_to_their_kind(self):
        theirs = self.scripts["filter"].theirs
        self.with_filters(wave={"shape": "sine", "horizontalamplitude": 4, "strength": 0.5,
                                "deep": False, "colour": object(), "filename": ""},
                          pixelize={"pixelWidth": 10, "pixelHeight": 10},
                          smalltiles={"numberOfTiles": 2})
        self.assertEqual(theirs("wave", {"shape": "flat", "horizontalamplitude": 6.0,
                                         "strength": 1, "deep": True})[1],
                         {"shape": "flat", "horizontalamplitude": 6, "strength": 1, "deep": True})
        for words, asked in (
                ("keeps shape as words", {"shape": 3}), ("keeps deep as true or false", {"deep": 1}),
                ("as a whole number", {"horizontalamplitude": 2.5}),
                ("keeps strength as a number", {"strength": "1"}),
                ("from 0 to 1000 for horizontalamplitude", {"horizontalamplitude": 5000}),
                ("something a call can't give it", {"colour": "red"}),
                ("something a call can't give it", {"filename": "/etc/hosts"}),
                ("as plain words", {"shape": "/etc/hosts"}),
                ("as plain words", {"shape": '<pattern filename="me">'}),
                ("no setting called size", {"size": 2})):
            with self.subTest(asked=asked):
                self.refused(words, theirs, "wave", asked)
        for size in (0, -8):
            self.refused("from 1 to 1000 for pixelWidth", theirs, "pixelize", {"pixelWidth": size})
        # Krita divides by this one.
        for tiles in (0, -2, 33):
            self.refused("from 1 to 32 for numberOfTiles", theirs, "smalltiles", {"numberOfTiles": tiles})

    def test_a_repeating_picture_is_drawn_as_far_as_the_filter_looks(self):
        sides = self.scripts["filter"].sides
        self.with_filters(blur={"horizRadius": 5, "vertRadius": 5}, invert={},
                          pixelize={"pixelWidth": 10, "pixelHeight": 7})
        self.assertEqual(sides("invert", {}), [32, 32])
        self.assertEqual(sides("blur", {"horizRadius": 99.5}), [132, 132])
        # Whole blocks each way, with what Krita itself uses when not said.
        self.assertEqual(sides("pixelize", {}), [40, 35])
        self.assertEqual(sides("pixelize", {"pixelWidth": 256}), [256, 35])

    def test_layers_of_the_call_before_are_kept_too(self):
        layers = self.scripts["layers"]
        job = self.opened("tile", {}, {"stone": self.stone})
        picture = job.named("stone")

        def call(name, went_on):
            path = os.path.join(self.folder, "layers.kra")
            with open(path, "w") as file:
                file.write(name)
            layers.keep(job, picture, path, {"made": name}, went_on)

        def kept():
            found = []
            for when in (layers.LAST, layers.BEFORE):
                layered, note = layers.kept(job, picture, when)
                if os.path.isfile(layered):
                    with open(layered) as file:
                        found.append((file.read(), self.kit.read_json(note, 99)["made"]))
            return found

        call("one", None)
        self.assertEqual(kept(), [("one", "one")])
        call("two", layers.LAST)
        self.assertEqual(kept(), [("two", "two"), ("one", "one")])
        # Two was turned down or undone, so three goes on from one.
        call("three", layers.BEFORE)
        self.assertEqual(kept(), [("three", "three"), ("one", "one")])
        call("four", layers.LAST)
        self.assertEqual(kept(), [("four", "four"), ("three", "three")])
        # On most disks two names that differ only in capitals are one.
        names = [job.kept({"asset": asset}, ".kra").casefold() for asset in ("rock", "Rock", "rocK")]
        self.assertEqual(len(set(names)), 3)

    def test_a_layers_size_goes_with_its_picture(self):
        layers = self.scripts["layers"]
        document = types.SimpleNamespace(width=lambda: 4, height=lambda: 2)
        layer = types.SimpleNamespace(name=lambda: "Moss")
        job = self.opened("tile", {}, {"stone": self.stone})
        for asked in ({"width": 9}, {"height": 9}, {"pixel_art": True}, {"width": 9, "colour": "#fff000"}):
            self.refused("Name the layer's asset again", layers.set_up, job, layer, asked,
                         document, False, {})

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
        chosen = self.chosen
        for words in (None, "walk.kra", self.stone, "/etc/passwd"):
            self.refused("the full path of the Krita file", chosen, words)
        self.refused("no Krita file at that path", chosen, os.path.join(self.root, "none.kra"))
        for words in ("//art/share/walk.kra", r"\\art\share\walk.kra", r"/\art/share/walk.kra",
                      "/??/UNC/art/share/walk.kra", r"/\??\UNC\art\share\walk.kra".replace("/", "", 1),
                      r"\\?\UNC\art\share\walk.kra", r"\\.\C:\walk.kra"):
            with self.subTest(words=words), self.assertRaises(self.kit.Problem):
                chosen(words)
        self.refused("on this computer", chosen, "//art/share/walk.kra")
        # On Windows only a path that starts with its drive is on this computer.
        animation = self.scripts["animation"]
        with mock.patch.object(animation, "os", mock.Mock(wraps=os, path=ntpath)) as windows, \
                mock.patch.object(ntpath, "isabs", return_value=True), \
                mock.patch.object(ntpath, "isfile") as looked:
            windows.name = "nt"
            looked.return_value = False
            for words in ("\\??\\UNC\\art\\share\\walk.kra", "\\Device\\Mup\\art\\walk.kra", "/walk.kra", "C:walk.kra"):
                with self.subTest(words=words):
                    self.refused("on this computer", chosen, words)
            looked.assert_not_called()
            for words in ("C:\\Art\\walk.kra", "d:/Art/walk.kra"):
                self.refused("no Krita file at that path", chosen, words)

    def test_a_krita_file_that_shows_another_file_is_refused(self):
        chosen = self.chosen
        file = os.path.join(self.root, "walk.kra")

        def save(kind, name="maindoc.xml"):
            with zipfile.ZipFile(file, "w") as krita:
                krita.writestr(name, '<!DOCTYPE DOC><DOC xmlns="http://www.calligra.org/DTD/krita">'
                               '<IMAGE width="8" height="8"><layers><layer nodetype="grouplayer"><layers>'
                               '<layer name="filelayer" nodetype="%s" source="../art/me.png"/>'
                               '</layers></layer></layers></IMAGE></DOC>' % kind)

        save("paintlayer")
        self.assertEqual(chosen(file), self.own)
        for kind in ("filelayer", "&#102;ilelayer"):
            save(kind)
            self.refused("has a file layer", chosen, file)
        save('other" layertype="filelayer')
        self.refused("has a file layer", chosen, file)
        save("paintlayer", "other.xml")
        self.refused("Save it again in Krita", chosen, file)
        with open(file, "w") as other:
            other.write("not a Krita file")
        self.refused("Save it again in Krita", chosen, file)


    def test_a_krita_file_that_links_other_files_or_is_too_large_is_refused(self):
        chosen = self.chosen
        file = os.path.join(self.root, "walk.kra")
        start = ('<DOC xmlns="http://www.calligra.org/DTD/krita"><IMAGE width="%s" height="%s">'
                 '<layers>%s</layers></IMAGE></DOC>')

        def save(layers="", more=(), width=8, height=8):
            with zipfile.ZipFile(file, "w") as krita:
                krita.writestr("maindoc.xml", start % (width, height, layers))
                for name, text in more:
                    krita.writestr(name, text)

        def reference(src):
            return '<layer nodetype="referenceimages"><referenceimage src="%s"/></layer>' % src

        # A sound on this computer and a layer somebody named oddly are fine.
        # Reference pictures, wherever they are, are left out.
        save('<layer name="//ink" nodetype="paintlayer"/>' + "".join(
            '<layer nodetype="%s"><referenceimage src="%s">x</referenceimage></layer>' % given for given in (
                ("referenceimages", "reference_images/1.png"), ("referenceimages", "file:///home/sam/face.png"),
                ("referenceimages", r"\\art\share\face.png"), ('" layertype="referenceimages', "/face.png"))), [
            ("walk/audio/index.xml", '<audio><clip filePath="C:/Sounds/step.wav"/></audio>')])
        self.assertEqual(chosen(file), self.own)
        with zipfile.ZipFile(self.own) as own:
            self.assertTrue(own.read("maindoc.xml").decode().endswith(
                (start % (8, 8, '<layer name="//ink" nodetype="paintlayer"/>'))))
        # Shapes and text would be missing from the sheet, and can hold pictures that hold others.
        for layers, more in (('<layer nodetype="shapelayer"/>', ()), ('<layer layertype="ShapeLayer"/>', ()),
                             ("", [("walk/layers/layer3.shapelayer/content.svg", "<svg/>")]),
                             ("", [("walk/layers/mask4.shapeselection/content.xml", "<a/>")]),
                             ("", [("walk/layers/layer3/content.SVG", "<svg/>")])):
            with self.subTest(layers=layers, more=more):
                save(layers, more)
                self.refused("a vector layer or a vector selection", chosen, file)
        # Krita would cut the number down to the letter f.
        for kind in ("hologram", "ReferenceImages", "&#x10066;ilelayer"):
            save('<layer nodetype="%s"/>' % kind)
            self.refused("a kind of layer this can't draw", chosen, file)
        for kind in ("adjustmentlayer", "colorizeMask", "transformmask"):
            save('<layer nodetype="%s"/>' % kind)
            self.assertEqual(chosen(file), self.own)
        for path in ("//art/share/step.wav", r"\\art\share\step.wav", " //art/step.wav", "file://art/step.wav",
                     "file:////art/step.wav", "file:///%2Fart/step.wav", "file:art"):
            with self.subTest(path=path):
                save("", [("walk/audio/index.xml", '<audio><clip filePath="%s"/></audio>' % path)])
                self.refused("on another computer", chosen, file)
        # The settings of a filter, fill or transform layer are kept as words.
        def filtered(words, name="radius", kind="filterconfig"):
            save("", [("walk/layers/layer4." + kind, '<!DOCTYPE params><params version="1"><param type="string" '
                       'name="%s"><![CDATA[%s]]></param></params>' % (name, words))])
        for words in ("5", "0,0;0.5,0.7;1,1;", "a/b", ""):
            filtered(words)
            self.assertEqual(chosen(file), self.own)
        filtered("", "filename")
        self.assertEqual(chosen(file), self.own)
        save("", [("walk/layers/layer4.filterconfig", "")])
        self.assertEqual(chosen(file), self.own)
        for given in (("//art/share/one.png",), (r"\??\UNC\art\one.png", "any", "transformconfig"),
                      ("file://art/one.png",), ("one.png", "filename"), ("//art/one", "any", "FilterConfig")):
            with self.subTest(given=given):
                filtered(*given)
                self.refused("a filter or fill layer that uses another file", chosen, file)
        # Krita joins the words around an element inside a setting.
        for name, words in (("filename", "<b/>one.png"), ("any", "<b/>//art/share/one.png"),
                            ("any", "/<b/>/art/share/one.png"), ("filename", "<b>one.png</b>")):
            with self.subTest(words=words):
                save("", [("walk/layers/layer4.filterconfig",
                           '<params><param name="%s">%s</param></params>' % (name, words))])
                self.refused("a filter or fill layer that uses another file", chosen, file)
        # A few lines that spell each other out can fill the memory.
        laughs = ('<!DOCTYPE DOC [<!ENTITY a "ha"><!ENTITY b "%s">]><DOC><IMAGE width="8" height="8" name="&b;"/></DOC>'
                  % ("&a;" * 10))
        for words in (laughs.encode(), laughs.encode("utf-16")):
            with zipfile.ZipFile(file, "w") as krita:
                krita.writestr("maindoc.xml", words)
            self.refused("Save it again in Krita", chosen, file)
        # So can a setting that every element is given.
        gives = '<!DOCTYPE DOC [<!ATTLIST a b CDATA "%s">]><DOC><IMAGE width="8" height="8"/>%s</DOC>' % (
            "ha" * 50, "<a/>" * 50)
        for words in (gives.encode(), gives.encode("utf-16")):
            with zipfile.ZipFile(file, "w") as krita:
                krita.writestr("maindoc.xml", words)
            self.refused("Save it again in Krita", chosen, file)
        # Python and Krita might each read a different one of two.
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            for name in ("maindoc.xml", "MainDoc.xml"):
                with self.subTest(name=name):
                    save("", [(name, start % (8, 8, ""))])
                    self.refused("Save it again in Krita", chosen, file)
        save("", [("walk/layers/layer2.keyframes.xml", "<keyframes>")])
        self.refused("Save it again in Krita", chosen, file)
        save(width=100000, height=100000)
        self.refused("too large", chosen, file)
        for width in ("", "wide"):
            save(width=width)
            self.refused("Save it again in Krita", chosen, file)

    def test_krita_unpacks_no_more_than_a_part_says_it_holds(self):
        file = os.path.join(self.root, "walk.kra")
        chosen = lambda path: self.scripts["animation"].chosen_file(path, self.own)  # noqa: E731
        lists = '<DOC><IMAGE width="8" height="8"/></DOC>'
        large = 48 * 1024 * 1024

        def save(name, ways=zipfile.ZIP_DEFLATED, says=None):
            with zipfile.ZipFile(file, "w", zipfile.ZIP_DEFLATED) as krita:
                krita.writestr("maindoc.xml", lists)
                krita.writestr(name, b" " * large, compress_type=ways)
            if says is not None:
                with open(file, "rb") as given:
                    data = given.read()
                # The size it says is in the list at the end of the file.
                self.assertEqual(data.count(struct.pack("<L", large)), 2)
                with open(file, "wb") as changed:
                    changed.write(data.replace(struct.pack("<L", large), struct.pack("<L", says)))

        for name in ("walk/layers/layer2.keyframes.xml", "walk/layers/layer2"):
            with self.subTest(name=name):
                save(name, says=100)
                tracemalloc.start()
                try:
                    self.refused("Save it again in Krita", chosen, file)
                    most = tracemalloc.get_traced_memory()[1]
                finally:
                    tracemalloc.stop()
                self.assertLess(most, large // 4)
        # These two are unpacked without a limit, and Krita uses neither.
        for ways in (zipfile.ZIP_BZIP2, zipfile.ZIP_LZMA):
            with self.subTest(ways=ways):
                save("walk/layers/layer2", ways)
                self.refused("Save it again in Krita", chosen, file)

    def test_krita_reads_the_lists_as_they_were_checked(self):
        again = self.scripts["animation"].again
        # What Krita writes keeps its kind, elements, settings and words.
        for given, kept in (
                ("<!DOCTYPE DOC PUBLIC '-//KDE//DTD krita 2.0//EN' 'http://www.calligra.org/DTD/krita-2.0.dtd'>\n"
                 '<DOC xmlns="http://www.calligra.org/DTD/krita"><IMAGE name="A &amp; &quot;b&quot;&#10;c"/>\n</DOC>',
                 "<!DOCTYPE DOC>\n"
                 '<DOC xmlns="http://www.calligra.org/DTD/krita"><IMAGE name=\'A &amp; "b"&#10;c\'/>\n</DOC>'),
                ('<!DOCTYPE params><params><param name="curve"><![CDATA[0,0;<1>,1;]]></param></params>',
                 '<!DOCTYPE params>\n<params><param name="curve">0,0;&lt;1&gt;,1;</param></params>'),
                ('<svg xmlns:xlink="http://www.w3.org/1999/xlink"><use xlink:href="#a"/></svg>',) * 2,
                # Krita cuts a number this high down to the letter f, Python doesn't.
                ('<a b="&#x10066;ile">&#65638;<!-- c -->ile</a>', '<a b="\U00010066ile">\U00010066ile</a>'),
                ('<?xml version="1.0" encoding="latin-1"?><a b="\u00e9"/>'.encode("latin-1"), '<a b="\u00e9"/>')):
            given = given if isinstance(given, bytes) else given.encode()
            with self.subTest(given=given):
                start, _, words = again(given).decode().partition("?>\n")
                self.assertEqual((start, words), ('<?xml version="1.0" encoding="utf-8"', kept))
        self.assertEqual(again(b" \n"), b"")

    def test_krita_opens_only_what_was_checked(self):
        file = os.path.join(self.root, "walk.kra")
        start = '<DOC><IMAGE width="8" height="8"><layers><layer nodetype="%s"/></layers></IMAGE></DOC>'

        def made(*parts):
            whole = io.BytesIO()
            with zipfile.ZipFile(whole, "w", zipfile.ZIP_DEFLATED) as krita:
                for part, words in parts:
                    krita.writestr(part, words)
            return whole.getvalue()

        def second_name(first, second):
            part = zipfile.ZipInfo(first)
            part.extra = struct.pack("<HHBL", 0x7075, 5 + len(second), 1, zlib.crc32(first.encode())) + second.encode()
            return part

        fine, trick = start % "paintlayer", start % "filelayer"
        # A second list, which Krita follows and Python doesn't.
        with open(file, "wb") as krita:
            krita.write(two_lists(made(("mimetype", "application/x-krita"), ("maindoc.xml", fine)),
                                  made(("maindoc.xml", trick))))
        self.assertEqual(self.chosen(file), self.own)
        with open(self.own, "rb") as own:
            own = own.read()
        self.assertEqual((own.count(b"PK\3\4"), own.count(b"PK\6\7")), (2, 0))
        with zipfile.ZipFile(self.own) as own:
            self.assertIn(b"paintlayer", own.read("maindoc.xml"))
        # A second name, which newer Pythons follow and Krita doesn't.
        with open(file, "wb") as krita:
            krita.write(made((second_name("maindoc.xml", "notes.bin"), trick), (second_name("notes.txt", "maindoc.xml"), fine)))
        self.refused("has a file layer", self.chosen, file)
        # Krita doesn't say that its names are UTF-8.
        with open(file, "wb") as krita:
            krita.write(made(("maindoc.xml", fine), ("\u00c9b\u00e8ne \u7d75/layers/layer2", "ink" * 999)))
        without_a_word(file)
        self.chosen(file)
        with zipfile.ZipFile(self.own) as own:
            self.assertEqual(own.namelist(), ["maindoc.xml", "\u00c9b\u00e8ne \u7d75/layers/layer2"])
            self.assertEqual(own.read(own.namelist()[1]), b"ink" * 999)
        with mock.patch.object(self.scripts["animation"], "MOST_HELD", 2000):
            self.refused("too large", self.chosen, file)
        with mock.patch.object(self.scripts["animation"].shutil, "copyfileobj", side_effect=OSError(28, "full")):
            self.refused("has room for a copy", self.chosen, file)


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
        self.run_in_krita(os.path.join(SCRIPTS, script + ".py"), folder)
        with open(os.path.join(folder, "said.json"), encoding="utf-8") as file:
            return json.load(file)

    def run_in_krita(self, script, folder):
        """Runs one script on a job, which has to say what it did."""
        settings = {key: value for key, value in os.environ.items()
                    if not key.startswith(("XDG_", "PYTHON", "CASHEL_"))}
        settings.update(HOME=self.home, QT_QPA_PLATFORM="offscreen", PYTHONDONTWRITEBYTECODE="1",
                        CASHEL_BRIDGE_JOB=folder, CASHEL_BRIDGE_PLUGIN=PLUGIN,
                        CASHEL_BRIDGE_SCRIPT=script)
        done = subprocess.run([RUNNER, "-s", "bridge_test", "-f", "run"], env=settings, timeout=180,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        self.assertTrue(done.returncode == 0 and os.path.isfile(os.path.join(folder, "said.json")),
                        done.stderr.decode(errors="replace")[-3000:])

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

    def test_a_normal_map_leans_the_way_the_height_does(self):
        # A ridge as high as it is bright, brightest down its middle.
        ridge = lambda at: 20 + 6 * min(at, 63 - at)
        for name, pixel in (("across", lambda x, y: (ridge(x),) * 3 + (255,)),
                            ("down", lambda x, y: (ridge(y),) * 3 + (255,)),
                            # As bright as the first, in colours that differ.
                            ("green", lambda x, y: (0, ridge(x), 0, 255))):
            self.run_job("filter", "filter_picture", {"filter": "normal_map", "repeats": True},
                         {name: self.picture(name, 64, 64, pixel)})
            _, _, rows = read_png(self.back(name))
            first, second = (rows[32][16], rows[32][48]) if name != "down" else (rows[16][32], rows[48][32])
            with self.subTest(name=name):
                if name == "down":
                    # Green is up: the slope above the ridge faces up.
                    self.assertTrue(first[1] > 132 and second[1] < 124, (first, second))
                    self.assertTrue(abs(first[0] - 128) <= 1 and abs(second[0] - 128) <= 1)
                else:
                    # Red is right: the slope on the left faces left.
                    self.assertTrue(first[0] < 124 and second[0] > 132, (first, second))
                    self.assertTrue(abs(first[1] - 128) <= 1 and abs(second[1] - 128) <= 1)

    def test_a_filter_on_a_repeating_picture_meets_at_its_edges(self):
        # Moving a picture that repeats moves what the filter makes of it
        # and changes nothing else, so nowhere is an edge to the filter.
        rng = random.Random(5)
        noise = [[rng.randrange(256) for _ in range(48)] for _ in range(40)]
        pixel = lambda x, y: (noise[y % 40][x % 48], (5 * x) % 256, (6 * y) % 256, 255)
        here = self.picture("here", 48, 40, pixel)
        moved = self.picture("moved", 48, 40, lambda x, y: pixel((x + 24) % 48, (y + 16) % 40))
        for chosen, settings in (
                ("blur", {"radius": 100}), ("blur", {"radius": 7}), ("sharpen", {"radius": 20}),
                ("normal_map", {"radius": 20}), ("pixelate", {"size": 8}),
                ("lens blur", {"irisRadius": 30}),
                ("pixelize", {"pixelWidth": 6, "pixelHeight": 4})):
            self.run_job("filter", "filter_picture",
                         {"filter": chosen, "settings": settings, "repeats": True},
                         {"here": here, "moved": moved})
            one, two = read_png(self.back("here"))[2], read_png(self.back("moved"))[2]
            far = max(abs(a - b) for y in range(40) for x in range(48)
                      for a, b in zip(one[(y + 16) % 40][(x + 24) % 48], two[y][x]))
            with self.subTest(filter=chosen, settings=settings):
                self.assertLessEqual(far, 2)

    def test_every_filter_and_setting_named_is_one_krita_has(self):
        filters = load()["filter"].FILTERS
        script = os.path.join(self.root, "ask.py")
        with open(script, "w") as file:
            file.write("import json, os\nfrom krita import Krita\n"
                       "app = Krita.instance()\n"
                       "filters = {name: app.filter(name) for name in app.filters()}\n"
                       "has = {name: sorted(one.configuration().properties())\n"
                       "       for name, one in filters.items()}\n"
                       "with open(os.path.join(os.environ['CASHEL_BRIDGE_JOB'], 'said.json'), 'w') as file:\n"
                       "    json.dump(has, file)\n")
        folder = self.job("filter_picture", {}, {})
        self.run_in_krita(script, folder)
        with open(os.path.join(folder, "said.json")) as file:
            has = json.load(file)
        for name, known in filters.items():
            settings = set(known["fixed"]).union(*(one[4] for one in known["takes"].values()))
            with self.subTest(filter=name):
                self.assertIn(known["krita"], has)
                self.assertLessEqual(settings, set(has[known["krita"]]))

    def test_an_animation_becomes_a_sheet_with_its_timing(self):
        file = os.path.join(self.root, "walk.kra")
        colours = [(250, 0, 0), (0, 240, 0), (0, 0, 230)]
        krita_animation(file, 20, 12, [
            (lambda x, y, at=at: colours[at] + (255,) if x < 5 * (at + 1) else (0, 0, 0, 0))
            for at in range(3)], 2, 12)
        with open(file, "rb") as kept:
            before = kept.read()
        hero = self.picture("hero", 4, 4, lambda x, y: (9, 9, 9, 255))
        asked = {"asset": "hero", "file": file, "name": "walk", "columns": 2}
        said = self.run_job("animation", "animation_to_sheet", asked, {"hero": hero})
        self.assertIn("a sheet of 3 drawings, 20 x 12 pixels each in 2 columns, as the animation "
                      "walk: 0.50 seconds at 12 frames a second", said["says"])
        width, height, rows = read_png(self.back("hero"))
        self.assertEqual((width, height), (40, 24))
        for at, (x, y) in enumerate(((0, 0), (20, 0), (0, 12))):
            self.assertEqual((rows[y + 5][x + 1], rows[y + 5][x + 5 * at + 4], rows[y + 5][x + 19][3]),
                             (colours[at] + (255,), colours[at] + (255,), 0))
        with open(os.path.join(self.folder, "back", "hero.json"), encoding="utf-8") as told:
            told = json.load(told)
        self.assertEqual([one["frame"] for one in told["frames"]], [
            {"x": 0, "y": 0, "w": 20, "h": 12}, {"x": 20, "y": 0, "w": 20, "h": 12},
            {"x": 0, "y": 12, "w": 20, "h": 12}])
        # Two frames of twelve a second each, and half a second in all.
        self.assertEqual([one["duration"] for one in told["frames"]], [167, 166, 167])
        self.assertEqual(told["meta"]["frameTags"],
                         [{"name": "walk", "from": 0, "to": 2, "direction": "forward"}])
        with open(self.back("hero"), "rb") as sheet:
            sheet = sheet.read()
        self.assertEqual(told["meta"]["picture"], {"bytes": len(sheet), "ends": sheet[-32:].hex()})
        with open(file, "rb") as kept:
            self.assertEqual(kept.read(), before)

        said = self.run_job("animation", "animation_to_sheet",
                            {"asset": "hero", "file": file, "first": 2, "last": 3, "scale": 0.5},
                            {"hero": hero})
        self.assertIn("a sheet of 1 drawing, 10 x 6 pixels", said["says"])

        # Krita sees what was checked, and not a second list in the file.
        still = os.path.join(self.root, "still.kra")
        krita_animation(still, 20, 12, [lambda x, y: (7, 80, 160, 255)], 1, 12, "\u00c9b\u00e8ne \u7d75")
        without_a_word(still)
        with open(still, "rb") as shown:
            shown = shown.read()
        for name, data in (("still", shown), ("both", two_lists(shown, before))):
            with self.subTest(name=name):
                both = os.path.join(self.root, name + ".kra")
                with open(both, "wb") as kept:
                    kept.write(data)
                said = self.run_job("animation", "animation_to_sheet", {"asset": "hero", "file": both}, {"hero": hero})
                self.assertIn("a sheet of 1 drawing, 20 x 12 pixels", said.get("says", said))
                _, _, rows = read_png(self.back("hero"))
                self.assertEqual(rows[5][10], (7, 80, 160, 255))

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
        one = both["wall"] = self.back("wall")
        layers = [{"name": "Damp", "remove": True}, {"name": "Mud", "x": 10}]
        said = self.run_job("layers", "layer_picture", {"asset": "wall", "layers": layers}, both)
        self.assertNotIn("started again", said["says"])
        _, _, rows = read_png(self.back("wall"))
        self.assertEqual((rows[0][0], rows[3][2], rows[3][10]),
                         ((200, 200, 200, 255), (200, 200, 200, 255), (0, 0, 0, 255)))

        # An Undo of that call, or Studio turning it down, takes the
        # picture back to the call before it, and so do its layers.
        both["wall"] = one
        layers = [{"name": "Mud", "x": 6}]
        said = self.run_job("layers", "layer_picture", {"asset": "wall", "layers": layers}, both)
        self.assertIn("goes on from the layers as they were before the last call", said["says"])
        self.assertIn("Damp (multiply, 100%), Mud (normal, 100%)", said["says"])
        _, _, rows = read_png(self.back("wall"))
        self.assertEqual((rows[0][0], rows[3][2], rows[3][6]),
                         ((200, 0, 0, 255), (200, 0, 0, 255), (0, 0, 0, 255)))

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
