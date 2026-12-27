"""Run the GIMP bridge's scripts against a stand-in for GIMP's Python API.

No GIMP is needed. The stand-in keeps pictures as lists of pixels, reads and
writes real PNG files, and records every GIMP call the scripts make. Every
test picture is made here.
"""
import ast
import io
import json
import os
import re
import shutil
import struct
import sys
import tempfile
import threading
import time
import types
import unittest
import zlib
from pathlib import Path
from unittest import mock

from catalog import ROOT

PLUGIN = ROOT / "first-party" / "gimp-bridge"
ADAPTER = json.loads((PLUGIN / "gimp" / "bridge.json").read_text(encoding="utf-8"))
JOB_ID = "0123456789abcdef01234567"
WHITE, RED, MAGENTA, CLEAR = (255, 255, 255, 255), (200, 0, 0, 255), (255, 0, 255, 255), (0, 0, 0, 0)
# A folder name that ran Python through the first adapter, which pasted the
# job folder's path between triple single quotes.
CRAFTED = "x'''}); print('INJECTED'); dict({'a': r'''"
# GIMP 3.0's file-png-export settings: those every export procedure has,
# then the PNG plug-in's own.
PNG_EXPORT = {"run-mode", "image", "file", "options", "include-exif", "include-iptc", "include-xmp",
              "include-color-profile", "include-thumbnail", "include-comment", "interlaced",
              "compression", "bkgd", "offs", "phys", "time", "save-transparent", "optimize-palette",
              "format"}


def png(width, height, pixels):
    """A plain 8-bit RGBA PNG."""
    rows = b"".join(b"\x00" + bytes(c for p in pixels[y * width:(y + 1) * width] for c in p)
                    for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    head = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows))
            + chunk(b"IEND", b""))


def unpng(data):
    """Read a PNG that png() wrote: width, height and pixels."""
    at, idat, width, height = 8, b"", 0, 0
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        if kind == b"IHDR":
            width, height = struct.unpack(">II", body[:8])
        elif kind == b"IDAT":
            idat += body
        at += 12 + length
    raw = zlib.decompress(idat)
    pixels = []
    for y in range(height):
        row = raw[y * (width * 4 + 1) + 1:(y + 1) * (width * 4 + 1)]
        pixels += [tuple(row[x * 4:x * 4 + 4]) for x in range(width)]
    return width, height, pixels


def xcf(image):
    """The stand-in's working file: every layer, hidden ones too."""
    return json.dumps(dict(width=image.width, height=image.height,
                           layers=[dict(pixels=layer.pixels, visible=layer.visible)
                                   for layer in image.layers])).encode()


def shown(data):
    """What a stand-in working file shows."""
    saved = json.loads(data)
    out = [CLEAR] * (saved["width"] * saved["height"])
    for layer in reversed(saved["layers"]):
        if layer["visible"]:
            out = [tuple(top) if top[3] else under for under, top in zip(out, layer["pixels"])]
    return out


class Enum:
    def __init__(self, name, *members):
        for member in members:
            setattr(self, member, f"{name}.{member}")


class File:
    def __init__(self, path):
        self.path = path

    @classmethod
    def new_for_path(cls, path):
        return cls(path)

    def get_path(self):
        return self.path


class Color:
    def __init__(self, rgba):
        self.rgba = rgba

    @classmethod
    def new(cls, text):
        assert text.startswith("#") and len(text) == 7, text
        return cls(tuple(int(text[i:i + 2], 16) / 255 for i in (1, 3, 5)) + (1.0,))

    def get_rgba(self):
        return self.rgba


class Layer:
    def __init__(self, gimp, width, height, pixels, alpha=True):
        self.gimp, self.width, self.height = gimp, width, height
        self.pixels, self.alpha, self.visible = list(pixels), alpha, True
        self.id = gimp.next_id()

    def get_id(self):
        return self.id

    def get_visible(self):
        return self.visible

    def has_alpha(self):
        return self.alpha

    def add_alpha(self):
        self.gimp.log.append(("add_alpha",))
        self.alpha = True

    def get_pixel(self, x, y):
        return Color(tuple(c / 255 for c in self.pixels[y * self.width + x]))

    def edit_clear(self):
        image = self.gimp.owner(self)
        self.gimp.log.append(("edit_clear", len(image.selection)))
        for x, y in image.selection or {(x, y) for y in range(self.height) for x in range(self.width)}:
            r, g, b, _ = self.pixels[y * self.width + x]
            self.pixels[y * self.width + x] = (r, g, b, 0)

    def invert(self, linear):
        self.gimp.log.append(("invert", linear))
        self.pixels = [(255 - r, 255 - g, 255 - b, a) for r, g, b, a in self.pixels]

    def merge_filter(self, effect):
        self.gimp.log.append(("filter", effect.operation, dict(effect.config.values)))

    def __getattr__(self, name):
        if name in {"brightness_contrast", "hue_saturation", "colorize_hsl", "posterize",
                    "desaturate", "levels_stretch"}:
            return lambda *args: self.gimp.log.append((name,) + args)
        raise AttributeError(name)


class Image:
    def __init__(self, gimp, width, height, pixels, file=None):
        self.gimp, self.width, self.height = gimp, width, height
        self.layers = [Layer(gimp, width, height, pixels)]
        self.base, self.precision = gimp.load_base, gimp.Precision.U8_NON_LINEAR
        self.file, self.valid, self.selection, self.dirty = file, True, set(), False
        gimp.images.append(self)

    def get_width(self):
        return self.width

    def get_height(self):
        return self.height

    def get_base_type(self):
        return self.base

    def get_precision(self):
        return self.precision

    def convert_precision(self, precision):
        self.gimp.log.append(("convert_precision", precision))
        self.precision = precision

    def convert_rgb(self):
        self.gimp.log.append(("convert_rgb",))
        self.base = self.gimp.ImageBaseType.RGB

    def convert_indexed(self, dither, palette_type, colours, alpha_dither, remove_unused, palette):
        if self.gimp.palette_by_text and palette is None:
            raise TypeError("palette must be text here")
        self.gimp.log.append(("convert_indexed", dither, palette_type, colours, alpha_dither,
                              remove_unused, palette))
        self.base = self.gimp.ImageBaseType.INDEXED
        for layer in self.layers:
            layer.pixels = [(r, g, b, 255 if a >= 128 else 0) for r, g, b, a in layer.pixels]

    def get_layers(self):
        return list(self.layers)

    def get_floating_sel(self):
        return None

    def insert_layer(self, layer, parent, position):
        assert parent is None
        self.layers.insert(position, layer)

    def remove_layer(self, layer):
        self.layers.remove(layer)

    def scale(self, width, height):
        self.gimp.log.append(("scale", width, height, self.gimp.context.get("interpolation")))
        for layer in self.layers:
            layer.pixels = [layer.pixels[(y * self.height // height) * self.width + x * self.width // width]
                            for y in range(height) for x in range(width)]
            layer.width, layer.height = width, height
        self.width, self.height = width, height

    def crop(self, width, height, x0, y0):
        self.gimp.log.append(("crop", width, height, x0, y0))
        for layer in self.layers:
            layer.pixels = [layer.pixels[(y0 + y) * self.width + x0 + x]
                            for y in range(height) for x in range(width)]
            layer.width, layer.height = width, height
        self.width, self.height = width, height

    def matches(self, layer, colour):
        threshold = self.gimp.context.get("sample_threshold", 0)
        return {(x, y) for y in range(self.height) for x in range(self.width)
                if layer.pixels[y * self.width + x][3] > 0 and all(
                    abs(a / 255 - b) <= threshold + 1e-6
                    for a, b in zip(layer.pixels[y * self.width + x][:3], colour[:3]))}

    def choose(self, operation, chosen):
        self.selection = chosen if operation == self.gimp.ChannelOps.REPLACE else self.selection | chosen

    def select_color(self, operation, layer, color):
        self.gimp.log.append(("select_color", color.get_rgba()))
        self.choose(operation, self.matches(layer, color.get_rgba()))

    def select_contiguous_color(self, operation, layer, x, y):
        self.gimp.log.append(("select_contiguous_color", x, y))
        same = self.matches(layer, layer.get_pixel(x, y).get_rgba())
        found, todo = set(), [(x, y)] if (x, y) in same else []
        while todo:
            here = todo.pop()
            if here in found:
                continue
            found.add(here)
            px, py = here
            todo += [p for p in ((px + 1, py), (px - 1, py), (px, py + 1), (px, py - 1)) if p in same]
        self.choose(operation, found)

    def select_item(self, operation, layer):
        self.choose(operation, {(x, y) for y in range(self.height) for x in range(self.width)
                                if layer.pixels[y * self.width + x][3] > 0})

    def set_file(self, file):
        self.file = file

    def get_file(self):
        return self.file

    def clean_all(self):
        self.dirty = False

    def undo_disable(self):
        pass

    def delete(self):
        self.valid = False

    def is_valid(self):
        return self.valid

    def visible(self):
        """What shows: the visible layers over each other, top layer first."""
        out = [CLEAR] * (self.width * self.height)
        for layer in reversed(self.layers):
            if layer.visible:
                out = [top if top[3] else under for under, top in zip(out, layer.pixels)]
        return out


class Gimp:
    """The parts of GIMP 3's libgimp the scripts use."""

    def __init__(self):
        self.log, self.images, self.displays, self.messages, self.loaded = [], [], [], [], []
        self.context, self.saved_context, self.ids = {}, [], 0
        self.palette_by_text, self.fail_load = False, False
        self.RunMode = Enum("RunMode", "NONINTERACTIVE")
        self.InterpolationType = Enum("InterpolationType", "NONE", "LINEAR", "CUBIC", "NOHALO", "LOHALO")
        self.ChannelOps = Enum("ChannelOps", "REPLACE", "ADD")
        self.ImageBaseType = Enum("ImageBaseType", "RGB", "GRAY", "INDEXED")
        self.Precision = Enum("Precision", "U8_NON_LINEAR", "U16_NON_LINEAR")
        self.HueRange = Enum("HueRange", "ALL")
        self.DesaturateMode = Enum("DesaturateMode", "LUMINANCE")
        self.ConvertDitherType = Enum("ConvertDitherType", "NONE", "FS")
        self.ConvertPaletteType = Enum("ConvertPaletteType", "GENERATE")
        self.SelectCriterion = Enum("SelectCriterion", "COMPOSITE")
        self.PDBStatusType = Enum("PDBStatusType", "SUCCESS", "EXECUTION_ERROR")
        self.load_base = self.ImageBaseType.RGB
        self.png_status = self.PDBStatusType.SUCCESS
        gimp = self

        class Display:
            @staticmethod
            def new(image):
                gimp.displays.append(image)

        class LayerApi:
            @staticmethod
            def new_from_visible(image, dest, name):
                assert image is dest
                return Layer(gimp, image.width, image.height, image.visible())

        class Selection:
            @staticmethod
            def is_empty(image):
                return not image.selection

            @staticmethod
            def none(image):
                image.selection = set()

            @staticmethod
            def bounds(image):
                xs = [x for x, _ in image.selection]
                ys = [y for _, y in image.selection]
                return True, True, min(xs), min(ys), max(xs) + 1, max(ys) + 1

        class Config:
            def __init__(self, names=None):
                self.values, self.names = {}, names

            def set_property(self, key, value):
                # GIMP refuses a setting its procedure does not have.
                if self.names is not None and key not in self.names:
                    raise TypeError(f"no property named {key}")
                self.values[key] = value

        class Values:
            def __init__(self, status):
                self.status = status

            def index(self, at):
                assert at == 0
                return self.status

        class PngExport:
            def create_config(self):
                return Config(PNG_EXPORT)

            def run(self, config):
                values = dict(config.values)
                assert values.pop("run-mode") == gimp.RunMode.NONINTERACTIVE
                image, file = values.pop("image"), values.pop("file")
                # A PNG holds one layer: the scripts must flatten first.
                assert len(image.layers) == 1, "save a flattened picture"
                gimp.log.append(("file-png-export", values))
                if gimp.png_status == gimp.PDBStatusType.SUCCESS:
                    Path(file.get_path()).write_bytes(png(image.width, image.height, image.layers[0].pixels))
                return Values(gimp.png_status)

        class Pdb:
            @staticmethod
            def lookup_procedure(name):
                return PngExport() if name == "file-png-export" else None

        class DrawableFilter:
            def __init__(self, operation):
                self.operation, self.config = operation, Config()

            @classmethod
            def new(cls, layer, operation, name):
                return cls(operation)

            def get_config(self):
                return self.config

            def update(self):
                pass

        self.Display, self.Layer, self.Selection, self.DrawableFilter = Display, LayerApi, Selection, DrawableFilter
        self.pdb = Pdb()
        for name in ("interpolation", "sample_threshold", "sample_merged", "sample_criterion",
                     "sample_transparent", "diagonal_neighbors", "antialias", "feather"):
            setattr(self, "context_set_" + name, lambda value, name=name: self.context.__setitem__(name, value))

    def next_id(self):
        self.ids += 1
        return self.ids

    def owner(self, layer):
        return next(image for image in self.images if layer in image.layers)

    def context_push(self):
        self.saved_context.append(dict(self.context))

    def context_pop(self):
        self.context = self.saved_context.pop()

    def file_load(self, run_mode, file):
        assert run_mode == self.RunMode.NONINTERACTIVE
        self.loaded.append(file.get_path())
        if self.fail_load:
            return None
        data = Path(file.get_path()).read_bytes()
        if not file.get_path().endswith(".xcf"):
            return Image(self, *unpng(data))
        saved = json.loads(data)
        image = Image(self, saved["width"], saved["height"], [CLEAR] * (saved["width"] * saved["height"]), file)
        image.layers = []
        for layer in saved["layers"]:
            image.layers.append(Layer(self, saved["width"], saved["height"], map(tuple, layer["pixels"])))
            image.layers[-1].visible = layer["visible"]
        return image

    def get_pdb(self):
        return self.pdb

    def file_save(self, run_mode, image, file, options):
        # Only the working file is saved this way. PNGs go through
        # file-png-export with every setting chosen.
        assert run_mode == self.RunMode.NONINTERACTIVE and options is None
        assert file.get_path().endswith(".xcf"), file.get_path()
        Path(file.get_path()).write_bytes(xcf(image))

    def floating_sel_anchor(self, layer):
        raise AssertionError("no floating selection here")

    def displays_flush(self):
        pass

    def message(self, text):
        self.messages.append(text)

    def person_saves(self, image, path=None):
        """Ctrl+S, or Save As when a path is given: GIMP writes the whole file, then renames it."""
        if path:
            image.file = File(path)
        target = image.file.get_path()
        Path(target + ".part").write_bytes(xcf(image))
        os.replace(target + ".part", target)


def stand_ins(gimp):
    gi = types.ModuleType("gi")
    gi.require_version = lambda name, version: None
    repository = types.ModuleType("gi.repository")
    repository.Gimp, repository.Gio, repository.Gegl = gimp, types.SimpleNamespace(File=File), \
        types.SimpleNamespace(Color=Color)
    gi.repository = repository
    return {"gi": gi, "gi.repository": repository}


def until(check, seconds=5):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if check():
            return True
        time.sleep(0.01)
    return False


class Bridge(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(os.path.realpath(scratch.name))
        self.scripts = self.root / "plugin"
        shutil.copytree(PLUGIN / "gimp", self.scripts)
        self.gimp = Gimp()
        self.path = list(sys.path)
        self.bytecode = sys.dont_write_bytecode
        self.addCleanup(self.restore)
        sys.path.insert(0, str(self.scripts))
        sys.dont_write_bytecode = True
        # The scripts print what they tell the artist. Keep test output quiet.
        quiet = mock.patch("sys.stdout", new_callable=io.StringIO)
        self.out = quiet.start()
        self.addCleanup(quiet.stop)
        import cashel_job
        cashel_job.LOOK = 0.01
        self.helper = cashel_job

    def restore(self):
        sys.path[:] = self.path
        sys.modules.pop("cashel_job", None)
        sys.dont_write_bytecode = self.bytecode

    def job(self, tool, arguments=None, picture=None, content="v1", game="meadow", change=None):
        width, height, pixels = picture or (2, 2, [RED] * 4)
        folder = self.root / "bridges" / "jobs" / JOB_ID
        if folder.exists():
            shutil.rmtree(folder)
        (folder / "out").mkdir(parents=True)
        (folder / "back").mkdir()
        work = self.root / "bridges" / "work" / "cashel.gimp-bridge" / game
        work.mkdir(parents=True, exist_ok=True)
        (folder / "out" / "hero.png").write_bytes(png(width, height, pixels))
        entry = dict(link=f"{game}/hero", asset="hero", name="Hero", kind="image",
                     file="out/hero.png", back="back/hero.png", content=content)
        handoff = dict(layout=1, job=JOB_ID, plugin="cashel.gimp-bridge", tool=tool, game=game,
                       app=dict(name="GIMP", version="3.0.4"), way="open" if tool == "edit_in_gimp" else "job",
                       arguments=arguments or {}, objects=[entry], work=str(work))
        if change:
            change(handoff)
        (folder / "job.json").write_text(json.dumps(handoff), encoding="utf-8")
        self.folder, self.work = folder, work
        return folder

    @staticmethod
    def code(way):
        """GIMP's batch command. Studio pastes nothing into it."""
        args = ADAPTER[way]
        return args[args.index("-b") + 1]

    @staticmethod
    def batch(way, script, modules=None, folder=None):
        """Run GIMP's batch command as Studio starts it: paths only in the environment."""
        env = {"CASHEL_BRIDGE_SCRIPT": str(script)}
        if folder is not None:
            env["CASHEL_BRIDGE_JOB"] = str(folder)
        with mock.patch.dict(sys.modules, modules or {}), mock.patch.dict(os.environ, env):
            exec(compile(Bridge.code(way), "<gimp batch>", "exec"), {})

    def run_tool(self, script, folder, scripts=None):
        """Run a job as GIMP's batch command would. Returns what it said."""
        try:
            self.batch("job", (scripts or self.scripts) / script, stand_ins(self.gimp), folder)
        except RuntimeError:
            pass
        return json.loads((folder / "said.json").read_text(encoding="utf-8"))

    def back(self):
        path = self.folder / "back" / "hero.png"
        return unpng(path.read_bytes()) if path.exists() else None

    def leftovers(self):
        return sorted(p.name for p in self.folder.iterdir() if p.name not in {"job.json", "said.json", "out", "back"})


class Adapter(Bridge):
    def test_the_adapter_runs_python_in_gimp_3_with_and_without_a_window(self):
        self.assertEqual(ADAPTER["least"], "3.0")
        self.assertEqual((ADAPTER["script"], ADAPTER["sends"], ADAPTER["brings"]), ("py", ["png"], ["png"]))
        for way in ("job", "open"):
            args = ADAPTER[way]
            self.assertIn("--batch-interpreter=python-fu-eval", args)
            self.assertEqual(args.count("-b"), 1)
            # The script and the job folder come from the environment Studio
            # sets, so no stand-in is pasted into GIMP's code or anywhere else.
            self.assertIn('os.environ.get("CASHEL_BRIDGE_SCRIPT", "")', args[args.index("-b") + 1])
            self.assertNotIn("${", " ".join(args))
            self.assertIn("-n", args)
        self.assertTrue({"-i", "--quit"} <= set(ADAPTER["job"]))
        self.assertFalse({"-i", "--quit"} & set(ADAPTER["open"]))
        self.assertTrue(all(0 < len(places) <= 16 for places in ADAPTER["find"].values()))
        self.assertTrue(1 <= ADAPTER["seconds"] <= 600)

    def test_every_tool_names_files_that_exist(self):
        manifest = json.loads((PLUGIN / "cashel-plugin.json").read_text(encoding="utf-8"))
        tools = [part for part in manifest["studio_parts"] if part["kind"] == "tool"]
        self.assertEqual({tool["id"] for tool in tools},
                         {"edit_in_gimp", "resize_picture", "filter_picture", "tidy_picture"})
        for tool in tools:
            self.assertTrue((PLUGIN / tool["script"]).is_file())
            self.assertTrue((PLUGIN / tool["input"]).is_file())
            faces = tool.get("faces", [])
            self.assertTrue(all(len(face["label"]) <= 40 for face in faces))
            self.assertEqual(tool.get("app") == "open", tool["id"] == "edit_in_gimp")
            # A button hands no arguments, so only tools whose defaults do
            # something useful have one: the assistant chooses a filter.
            self.assertEqual(bool(faces), tool["id"] != "filter_picture")
            examples = [json.loads(block) for page in (PLUGIN / "docs").glob("*.md")
                        for block in re.findall(r"```cashel-call\n(.*?)```", page.read_text(encoding="utf-8"),
                                                re.S)]
            mine = [example for example in examples if example["tool"] == tool["id"]]
            self.assertTrue(mine, tool["id"])
            for example in mine:
                # A test step's socket must be one of the tool's faces.
                if "socket" in example:
                    self.assertIn(example["socket"], {face["socket"] for face in faces})

    def test_batch_command_keeps_awkward_paths_whole(self):
        # GIMP's code reads the script's path from CASHEL_BRIDGE_SCRIPT, so
        # no quote, brace or backslash in a folder name can end a string in it.
        for script in ("/Users/Ann Smith/it's/gimp/edit.py",
                       "/Users/Ann/x'''y/gimp/edit.py",
                       '/home/ann/say "hi"/gimp/tidy.py',
                       '/home/ann/x"""; print("INJECTED"); s = r"""y/gimp/resize.py',
                       f"/home/ann/{CRAFTED}/gimp/resize.py",
                       "/home/ann/${job} ${plugin}/gimp/tidy.py",
                       "C:\\Users\\Séan\\plugins\\gimp\\tidy.py",
                       "C:\\Users\\Ann'''s\\it's\\gimp\\resize.py"):
            for way in ("job", "open"):
                ran = []
                runpy = types.ModuleType("runpy")
                runpy.run_path = lambda path, **named: ran.append((path, named))
                with mock.patch("os.path.isfile", return_value=True):
                    self.batch(way, script, dict(stand_ins(self.gimp), runpy=runpy))
                self.assertEqual(ran, [(script, {"run_name": "__main__"})], script)
        self.assertNotIn("INJECTED", self.out.getvalue())

    def test_no_path_ever_enters_gimps_code(self):
        # Filling the stand-ins as Studio would changes no argument, because
        # there are none: the script's path is read inside GIMP, never pasted.
        crafted = '/home/ann/x"""; print("INJECTED"); s = r"""y/gimp/resize.py'
        for way in ("job", "open"):
            args = ADAPTER[way]
            filled = [arg.replace("${script}", crafted).replace("${job}", crafted).replace("${plugin}", crafted)
                      for arg in args]
            self.assertEqual(filled, args)
            tree = ast.parse(self.code(way))
            kept = [node.value for node in tree.body
                    if isinstance(node, ast.Assign) and getattr(node.targets[0], "id", None) == "s"]
            self.assertEqual([ast.unparse(value) for value in kept],
                             ["os.environ.get('CASHEL_BRIDGE_SCRIPT', '')"])
            # The code's only strings are its own: the message, the variable's
            # name, an empty default and __main__.
            texts = {node.value for node in ast.walk(tree)
                     if isinstance(node, ast.Constant) and isinstance(node.value, str)}
            self.assertEqual(texts - {"CASHEL_BRIDGE_SCRIPT", "", "__main__"},
                             {"GIMP cannot reach this plugin's scripts. A GIMP installed as a Snap cannot: "
                              "use GIMP from gimp.org, Flatpak or your system's packages."})

    def test_a_folder_name_written_as_python_runs_nothing(self):
        crafted = self.root / CRAFTED / "gimp"
        shutil.copytree(self.scripts, crafted)
        said = self.run_tool("resize.py", self.job("resize_picture"), scripts=crafted)
        self.assertEqual(said, {"says": "Hero: 2 by 2 pixels to 1 by 1."})
        self.assertEqual(self.back()[:2], (1, 1))
        self.assertNotIn("INJECTED", self.out.getvalue())

    def test_a_script_gimp_cannot_reach_is_named_plainly(self):
        missing = self.root / "hidden" / "resize.py"
        # A hidden job stops, and GIMP's output carries the words.
        with self.assertRaises(SystemExit) as stopped:
            self.batch("job", missing)
        self.assertIn("A GIMP installed as a Snap cannot", stopped.exception.code)
        # Nothing reads an open GIMP's output, so GIMP shows the words itself.
        self.batch("open", missing, stand_ins(self.gimp))
        self.assertEqual(len(self.gimp.messages), 1)
        self.assertIn("A GIMP installed as a Snap cannot", self.gimp.messages[0])
        self.assertEqual(self.gimp.displays, [])
        # A GIMP that was given no script at all says the same, and runs nothing.
        with mock.patch.dict(os.environ), self.assertRaises(SystemExit):
            os.environ.pop("CASHEL_BRIDGE_SCRIPT", None)
            exec(compile(self.code("job"), "<gimp batch>", "exec"), {})


class Resize(Bridge):
    def test_doubles_pixel_art_with_nearest(self):
        folder = self.job("resize_picture", {"percent": 200, "method": "nearest"},
                          (2, 1, [RED, WHITE]))
        said = self.run_tool("resize.py", folder)
        self.assertEqual(said, {"says": "Hero: 2 by 1 pixels to 4 by 2."})
        self.assertEqual(self.back(), (4, 2, [RED, RED, WHITE, WHITE] * 2))
        self.assertIn(("scale", 4, 2, "InterpolationType.NONE"), self.gimp.log)
        self.assertEqual(self.gimp.context, {})
        self.assertEqual(self.leftovers(), [])

    def test_fits_inside_a_size_or_stretches_to_it(self):
        picture = (20, 10, [RED] * 200)
        for arguments, size in (({"width": 8, "height": 8}, (8, 4)),
                                ({"height": 5}, (10, 5)),
                                ({"width": 8, "height": 8, "keep_shape": False}, (8, 8))):
            said = self.run_tool("resize.py", self.job("resize_picture", arguments, picture))
            self.assertEqual(said["says"], f"Hero: 20 by 10 pixels to {size[0]} by {size[1]}.")
            self.assertEqual(self.back()[:2], size)
        self.assertIn(("scale", 8, 8, "InterpolationType.CUBIC"), self.gimp.log)

    def test_refuses_unclear_or_oversized_sizes_and_skips_no_change(self):
        cases = (({"percent": 40, "width": 4}, "not a percent and a size"),
                 ({"width": 4, "keep_shape": False}, "both a width and a height"),
                 ({"percent": 1000}, "too big for Studio"),
                 ({"percent": 200, "method": "sinc"}, "Choose method"))
        for arguments, words in cases:
            said = self.run_tool("resize.py", self.job("resize_picture", arguments, (3300, 1, [RED] * 3300)))
            self.assertIn(words, said.get("problem", ""))
            self.assertIsNone(self.back())
        said = self.run_tool("resize.py", self.job("resize_picture", {"percent": 100}))
        self.assertEqual(said, {"says": "Hero: already 2 by 2 pixels. No change."})
        self.assertIsNone(self.back())

    def test_the_button_halves_the_picture(self):
        said = self.run_tool("resize.py", self.job("resize_picture", {}, (8, 4, [RED] * 32)))
        self.assertEqual(said, {"says": "Hero: 8 by 4 pixels to 4 by 2."})
        self.assertEqual(self.back()[:2], (4, 2))
        self.assertIn(("scale", 4, 2, "InterpolationType.CUBIC"), self.gimp.log)
        said = self.run_tool("resize.py", self.job("resize_picture", {}, (1, 1, [RED])))
        self.assertEqual(said, {"says": "Hero: already 1 by 1 pixels. No change."})

    def test_the_default_percent_beside_a_size_is_left_out(self):
        for percent in (50, None):
            said = self.run_tool("resize.py", self.job("resize_picture", {"percent": percent, "width": 64},
                                                       (128, 32, [RED] * 4096)))
            self.assertEqual(said, {"says": "Hero: 128 by 32 pixels to 64 by 16."})


class Export(Bridge):
    def test_the_png_holds_no_metadata_and_a_failed_export_is_told(self):
        self.run_tool("resize.py", self.job("resize_picture"))
        settings = [entry[1] for entry in self.gimp.log if entry[0] == "file-png-export"]
        self.assertEqual(settings, [{
            "interlaced": False, "bkgd": False, "offs": False, "phys": False, "time": False,
            "save-transparent": False, "include-exif": False, "include-iptc": False, "include-xmp": False,
            "include-thumbnail": False, "include-comment": False}])
        self.gimp.png_status = self.gimp.PDBStatusType.EXECUTION_ERROR
        said = self.run_tool("resize.py", self.job("resize_picture"))
        self.assertEqual(said, {"problem": "GIMP did not finish writing the PNG."})
        self.assertIsNone(self.back())
        self.assertEqual(self.leftovers(), [])


class Filter(Bridge):
    def test_each_filter_makes_its_gimp_call(self):
        expected = {
            "blur": ("filter", "gegl:gaussian-blur", {"std-dev-x": 2.0, "std-dev-y": 2.0}),
            "sharpen": ("filter", "gegl:unsharp-mask", {"std-dev": 3.0, "scale": 0.5}),
            "pixelate": ("filter", "gegl:pixelize", {"size-x": 4, "size-y": 4}),
            "brightness": ("brightness_contrast", 0.2, 0.0),
            "contrast": ("brightness_contrast", 0.0, 0.2),
            "saturation": ("hue_saturation", "HueRange.ALL", 0.0, 0.0, 30.0, 0.0),
            "hue": ("hue_saturation", "HueRange.ALL", 30.0, 0.0, 0.0, 0.0),
            "colorize": ("colorize_hsl", 200.0, 50.0, 0.0),
            "posterize": ("posterize", 8),
            "grayscale": ("desaturate", "DesaturateMode.LUMINANCE"),
            "invert": ("invert", False),
            "auto_levels": ("levels_stretch",),
        }
        for name, call in expected.items():
            self.gimp.log.clear()
            said = self.run_tool("filter.py", self.job("filter_picture", {"filter": name}))
            self.assertIn("says", said, name)
            self.assertIn(call, self.gimp.log, name)
            self.assertIsNotNone(self.back(), name)
        self.run_tool("filter.py", self.job("filter_picture", {"filter": "invert"}))
        self.assertEqual(self.back()[2], [(55, 255, 255, 255)] * 4)

    def test_amounts_are_checked_and_grey_pictures_become_colour(self):
        self.gimp.load_base = self.gimp.ImageBaseType.GRAY
        said = self.run_tool("filter.py", self.job("filter_picture", {"filter": "brightness", "amount": -25}))
        self.assertEqual(said, {"says": "Hero: brightness changed by -25."})
        self.assertIn(("convert_rgb",), self.gimp.log)
        self.assertIn(("brightness_contrast", -0.25, 0.0), self.gimp.log)
        for arguments, words in (({"filter": "invert", "amount": 3}, "takes no amount"),
                                 ({"filter": "blur", "amount": 500}, "from 0.5 to 100"),
                                 ({"filter": "posterize", "amount": 2.5}, "whole number"),
                                 ({"filter": "emboss"}, "Choose a filter"),
                                 ({}, "Choose a filter")):
            said = self.run_tool("filter.py", self.job("filter_picture", arguments))
            self.assertIn(words, said.get("problem", ""))
            self.assertIsNone(self.back())


class Tidy(Bridge):
    # A red ring on white, with white inside the ring.
    RING = (5, 5, [WHITE] * 5 + [WHITE, RED, RED, RED, WHITE] + [WHITE, RED, WHITE, RED, WHITE]
            + [WHITE, RED, RED, RED, WHITE] + [WHITE] * 5)

    def test_clears_the_background_but_not_enclosed_pixels_then_trims(self):
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "background", "trim": True},
                                                 self.RING))
        self.assertEqual(said["says"], "Hero: made the background see-through; trimmed from 5 by 5 pixels "
                                       "to 3 by 3. Now 3 by 3 pixels.")
        width, height, pixels = self.back()
        self.assertEqual((width, height), (3, 3))
        self.assertEqual(pixels[4], WHITE)
        self.assertEqual(self.gimp.context, {})
        self.assertIn(("crop", 3, 3, 1, 1), self.gimp.log)

    def test_the_button_clears_the_background_and_trims(self):
        said = self.run_tool("tidy.py", self.job("tidy_picture", {}, self.RING))
        self.assertEqual(said["says"], "Hero: made the background see-through; trimmed from 5 by 5 pixels "
                                       "to 3 by 3. Now 3 by 3 pixels.")
        self.assertEqual(self.back()[:2], (3, 3))

    def test_settings_left_at_their_defaults_count_as_not_chosen(self):
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"tolerance": 0, "dither": False}, self.RING))
        self.assertIn("trimmed from 5 by 5 pixels to 3 by 3", said["says"])
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"trim": False}, self.RING))
        self.assertEqual(said["says"], "Hero: made the background see-through. Now 5 by 5 pixels.")
        self.assertEqual([p[3] for p in self.back()[2]].count(0), 16)
        self.gimp.log.clear()
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"trim": True, "tolerance": 0},
                                                 (3, 1, [CLEAR, RED, CLEAR])))
        self.assertEqual(said["says"], "Hero: trimmed from 3 by 1 pixels to 1 by 1. Now 1 by 1 pixels.")
        self.assertFalse([entry for entry in self.gimp.log if entry[0].startswith("select_contiguous")])

    def test_only_corners_of_the_top_left_colour_start_the_background(self):
        near = (250, 250, 250, 255)
        self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "background", "tolerance": 5},
                                          (4, 1, [WHITE, RED, RED, near])))
        self.assertEqual([p[3] for p in self.back()[2]], [0, 255, 255, 255])
        self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "background"},
                                          (4, 1, [WHITE, RED, RED, WHITE])))
        self.assertEqual([p[3] for p in self.back()[2]], [0, 255, 255, 0])

    def test_a_colour_goes_everywhere_and_a_missing_one_changes_nothing(self):
        keyed = (3, 1, [MAGENTA, RED, MAGENTA])
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "#FF00FF"}, keyed))
        self.assertEqual(said["says"], "Hero: made #ff00ff see-through. Now 3 by 1 pixels.")
        self.assertEqual([p[3] for p in self.back()[2]], [0, 255, 0])
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "#00ff00"}, keyed))
        self.assertEqual(said["says"], "Hero: found no pixels of that colour. No change.")
        self.assertIsNone(self.back())
        self.assertNotIn(("edit_clear", 0), self.gimp.log)

    def test_tolerance_reaches_close_colours(self):
        near = (3, 1, [MAGENTA, (250, 5, 250, 255), RED])
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "#ff00ff", "tolerance": 5}, near))
        self.assertIn("see-through", said["says"])
        self.assertEqual([p[3] for p in self.back()[2]], [0, 0, 255])

    def test_nothing_to_do_stays_as_it_is(self):
        clear = (2, 1, [CLEAR, RED])
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"transparent": "background"}, clear))
        self.assertEqual(said["says"], "Hero: the background was already see-through. No change.")
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"trim": True}))
        self.assertEqual(said["says"], "Hero: had no empty edges to trim. No change.")
        self.assertIsNone(self.back())
        said = self.run_tool("tidy.py", self.job("tidy_picture", {"trim": True}, (2, 1, [CLEAR, CLEAR])))
        self.assertIn("wholly see-through", said["problem"])

    def test_cuts_colours_with_either_palette_argument(self):
        for by_text in (False, True):
            self.gimp.palette_by_text = by_text
            said = self.run_tool("tidy.py", self.job("tidy_picture", {"colours": 16, "dither": True}))
            self.assertEqual(said["says"], "Hero: cut to at most 16 colours with dithering. Now 2 by 2 pixels.")
            self.assertIn(("convert_indexed", "ConvertDitherType.FS", "ConvertPaletteType.GENERATE", 16,
                           False, True, "" if by_text else None), self.gimp.log)
            self.assertIsNotNone(self.back())

    def test_refuses_unclear_requests(self):
        for arguments, words in (({"dither": True, "trim": True}, "Dithering goes with colours"),
                                 ({"tolerance": 10, "trim": True}, "Tolerance goes with transparent"),
                                 ({"transparent": "red"}, "#rrggbb"),
                                 ({"colours": 1}, "from 2 to 256")):
            said = self.run_tool("tidy.py", self.job("tidy_picture", arguments))
            self.assertIn(words, said.get("problem", ""))
            self.assertIsNone(self.back())


class HandOff(Bridge):
    def test_refuses_a_hand_off_that_is_not_for_this_tool(self):
        def two(handoff):
            handoff["objects"].append(dict(handoff["objects"][0], asset="other"))
        changes = (lambda h: h.update(plugin="cashel.other"),
                   lambda h: h.update(tool="filter_picture"),
                   lambda h: h.update(way="open"),
                   two,
                   lambda h: h["objects"][0].update(kind="model"),
                   lambda h: h["objects"][0].update(asset="../hero"),
                   lambda h: h["objects"][0].update(asset="con", link="meadow/con"),
                   lambda h: h["objects"][0].update(back="../hero.png"),
                   lambda h: h["objects"][0].update(link="other/hero"),
                   lambda h: h.update(work=str(self.root)))
        for change in changes:
            said = self.run_tool("resize.py", self.job("resize_picture", {"percent": 50}, change=change))
            self.assertIn("problem", said)
            self.assertIsNone(self.back())

    def test_refuses_a_folder_studio_did_not_name(self):
        folder = self.job("resize_picture", {"percent": 50})
        elsewhere = self.root / "elsewhere"
        elsewhere.mkdir()
        not_jobs = self.root / "bridges" / "notjobs" / JOB_ID
        not_hex = self.root / "bridges" / "jobs" / JOB_ID.upper()
        not_jobs.mkdir(parents=True)
        not_hex.mkdir()
        for named, words in ((str(elsewhere), "incomplete"),
                             (os.path.join("jobs", JOB_ID), "incomplete"),
                             (str(not_jobs), "incomplete"),
                             (str(not_hex), "incomplete"),
                             (str(self.root / "bridges" / "jobs" / ("f" * 24)), "Snap")):
            with mock.patch.dict(os.environ, {"CASHEL_BRIDGE_JOB": named}):
                with self.assertRaisesRegex(self.helper.Problem, words):
                    self.helper.job_folder()
        with mock.patch.dict(os.environ):
            os.environ.pop("CASHEL_BRIDGE_JOB", None)
            with self.assertRaisesRegex(self.helper.Problem, "incomplete"):
                self.helper.job_folder()
        with mock.patch.dict(os.environ, {"CASHEL_BRIDGE_JOB": str(folder)}):
            self.assertEqual(self.helper.job_folder(), str(folder))

    def test_refuses_pictures_studio_cannot_take(self):
        folder = self.job("resize_picture", {"percent": 50})
        (folder / "out" / "hero.png").write_bytes(b"not a picture")
        self.assertIn("incomplete or damaged", self.run_tool("resize.py", folder)["problem"])
        (folder / "out" / "hero.png").write_bytes(png(40000, 1, []) [:33] + b"\0" * 40)
        self.assertIn("too big for Studio", self.run_tool("resize.py", folder)["problem"])

    def test_a_failure_inside_gimp_says_nothing_about_paths(self):
        self.gimp.fail_load = True
        said = self.run_tool("filter.py", self.job("filter_picture", {"filter": "invert"}))
        self.assertEqual(said, {"problem": "GIMP could not open the PNG."})


class Edit(Bridge):
    def start(self, folder):
        modules = mock.patch.dict(sys.modules, stand_ins(self.gimp))
        env = mock.patch.dict(os.environ, {"CASHEL_BRIDGE_JOB": str(folder),
                                           "CASHEL_BRIDGE_SCRIPT": str(self.scripts / "edit.py")})
        modules.start()
        env.start()
        self.addCleanup(env.stop)
        self.addCleanup(modules.stop)
        code = compile(self.code("open"), "<gimp batch>", "exec")
        thread = threading.Thread(target=exec, args=(code, {}), daemon=True)
        shown = len(self.gimp.displays)
        thread.start()
        self.assertTrue(until(lambda: len(self.gimp.displays) > shown))
        return self.gimp.displays[-1], thread

    def close(self, image, thread):
        image.valid = False
        thread.join(5)
        self.assertFalse(thread.is_alive())

    def test_each_save_comes_back_until_the_window_closes(self):
        folder = self.job("edit_in_gimp", picture=(2, 1, [RED, WHITE]))
        image, thread = self.start(folder)
        xcf = self.work / "hero.xcf"
        self.assertEqual(image.get_file().get_path(), str(xcf))
        self.assertTrue(xcf.is_file())
        self.assertEqual(json.loads((self.work / "hero.studio.json").read_text()), {"content": "v1"})
        self.assertIsNone(self.back())

        # A new layer on top, and a hidden one: the PNG holds what shows.
        image.layers.insert(0, Layer(self.gimp, 2, 1, [CLEAR, MAGENTA]))
        hidden = Layer(self.gimp, 2, 1, [WHITE, WHITE])
        hidden.visible = False
        image.layers.insert(0, hidden)
        self.gimp.person_saves(image)
        self.assertTrue(until(lambda: self.back() == (2, 1, [RED, MAGENTA])))
        self.assertEqual(len(image.layers), 3)

        # File > Overwrite hero.png writes only Studio's PNG in the job folder.
        # The working file is saved with it, so its layers don't fall behind.
        image.layers[1].pixels = [WHITE, WHITE]
        (folder / "out" / "hero.png").write_bytes(png(2, 1, [WHITE, WHITE]))
        self.assertTrue(until(lambda: self.back() == (2, 1, [WHITE, WHITE])))
        self.assertEqual(shown(xcf.read_bytes()), [WHITE, WHITE])

        # Save As makes a separate copy, and GIMP says so once.
        self.gimp.person_saves(image, str(self.root / "copy.xcf"))
        self.assertTrue(until(lambda: self.gimp.messages))
        time.sleep(0.05)
        self.assertEqual(self.gimp.messages, ["This copy is separate. Save the original working file "
                                              "with Ctrl+S to update Studio."])
        self.assertEqual(self.back(), (2, 1, [WHITE, WHITE]))

        # A save of the original just before the window closes still comes back.
        image.layers[1].pixels = [RED, RED]
        self.gimp.person_saves(image, str(xcf))
        self.close(image, thread)
        self.assertEqual(self.back(), (2, 1, [RED, RED]))
        self.assertEqual(self.leftovers(), [])

    def test_reopens_the_working_file_or_keeps_the_older_one(self):
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        self.close(*self.start(folder))
        xcf = self.work / "hero.xcf"
        loaded = len(self.gimp.loaded)

        # The same Studio version reopens the layered file.
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        self.close(*self.start(folder))
        self.assertEqual(self.gimp.loaded[loaded:], [str(xcf)])

        # A newer Studio version starts afresh and keeps the older file.
        folder = self.job("edit_in_gimp", picture=(1, 1, [WHITE]), content="v2")
        self.close(*self.start(folder))
        previous = self.work / f"hero-previous-{JOB_ID}.xcf"
        self.assertEqual(shown(previous.read_bytes()), [RED])
        self.assertEqual(shown(xcf.read_bytes()), [WHITE])
        self.assertEqual(json.loads((self.work / "hero.studio.json").read_text()), {"content": "v2"})
        self.assertIn("Your earlier GIMP file doesn't match", self.gimp.messages[-1])
        self.assertIsNone(self.back())

    def test_a_save_made_just_before_quitting_is_sent_next_time(self):
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        self.close(image, thread)
        # GIMP quit before the script saw this save, so Studio's note is older.
        xcf, note = self.work / "hero.xcf", self.work / "hero.studio.json"
        image.layers[0].pixels = [MAGENTA]
        self.gimp.person_saves(image, str(xcf))
        saved = xcf.stat().st_mtime_ns
        os.utime(note, ns=(saved - 10**9, saved - 10**9))

        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        self.assertTrue(until(lambda: self.back() == (1, 1, [MAGENTA])))
        self.assertTrue(until(lambda: self.gimp.messages))
        self.assertEqual(self.gimp.messages, ["Your last save had not reached Studio, so it has been sent now."])
        self.close(image, thread)

        # Once Studio has it, its note is newer and nothing is sent again.
        note.write_text(json.dumps({"content": "v1"}), encoding="utf-8")
        os.utime(note, ns=(saved + 10**9, saved + 10**9))
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        self.close(*self.start(folder))
        self.assertIsNone(self.back())
        self.assertEqual(len(self.gimp.messages), 1)

    def test_a_second_save_studio_never_saw_is_sent_next_time_whatever_the_clock_says(self):
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        self.close(image, thread)
        # Saved again and GIMP quit at once. Studio's note on the save before
        # it came a moment later, so it is the newer of the two.
        xcf, note = self.work / "hero.xcf", self.work / "hero.studio.json"
        image.layers[0].pixels = [MAGENTA]
        self.gimp.person_saves(image, str(xcf))
        saved = xcf.stat().st_mtime_ns
        os.utime(note, ns=(saved + 10**9, saved + 10**9))

        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        self.assertTrue(until(lambda: self.back() == (1, 1, [MAGENTA])))
        self.close(image, thread)

    def test_an_overwrite_just_before_closing_leaves_a_working_file_that_matches_it(self):
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        xcf = self.work / "hero.xcf"
        source = folder / "out" / "hero.png"
        image.valid = False
        source.write_bytes(png(1, 1, [MAGENTA]))
        later = xcf.stat().st_mtime_ns + 10**9
        os.utime(source, ns=(later, later))
        thread.join(10)
        self.assertFalse(thread.is_alive())
        if self.back() is None:
            self.skipTest("the window was seen to close before the overwrite")
        self.assertEqual(self.back(), (1, 1, [MAGENTA]))
        self.assertEqual(shown(xcf.read_bytes()), [MAGENTA])
        previous = self.work / f"hero-previous-{JOB_ID}-layers.xcf"
        self.assertEqual(shown(previous.read_bytes()), [RED])

    def test_a_second_window_never_opens_the_same_working_file(self):
        folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
        image, thread = self.start(folder)
        beat = self.work / "hero.open.json"
        self.assertEqual(json.loads(beat.read_text())["job"], JOB_ID)
        self.close(image, thread)
        self.assertFalse(beat.exists())

        other = "f" * 24
        for age, opens in ((0, False), (60, False), (180, True)):
            with self.subTest(age=age):
                self.gimp.messages.clear()
                displays = len(self.gimp.displays)
                beat.write_text(json.dumps({"job": other, "at": time.time() - age}))
                folder = self.job("edit_in_gimp", picture=(1, 1, [RED]))
                if opens:
                    self.close(*self.start(folder))
                    self.assertFalse(beat.exists())
                    continue
                self.batch("open", self.scripts / "edit.py", stand_ins(self.gimp), folder)
                self.assertEqual(len(self.gimp.displays), displays)
                self.assertIn("still open in another GIMP window", self.gimp.messages[0])
                self.assertEqual(json.loads(beat.read_text())["job"], other)

    def test_a_refused_hand_off_is_told_in_gimp_and_opens_nothing(self):
        folder = self.job("edit_in_gimp", change=lambda h: h.update(way="job"))
        self.batch("open", self.scripts / "edit.py", stand_ins(self.gimp), folder)
        self.assertEqual(self.gimp.displays, [])
        self.assertEqual(self.gimp.messages, ["The picture hand-off is incomplete. Start the tool again from Studio."])
        self.assertFalse((self.work / "hero.xcf").exists())


if __name__ == "__main__":
    unittest.main()
