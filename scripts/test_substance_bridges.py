"""Run the Substance bridges' scripts against stand-ins for Painter and Designer.

No Adobe program is needed. The stand-ins keep projects and graphs in plain
files, write real PNG maps, and run each script's Qt timers in order. Every
test model and picture is made here.
"""
import hashlib
import json
import os
import runpy
import shutil
import struct
import sys
import tempfile
import time
import types
import unittest
import zlib
from pathlib import Path
from unittest import mock

from catalog import ROOT

# The plugins' own folders must stay as they are: no cache files in them.
sys.dont_write_bytecode = True

PAINTER = ROOT / "first-party" / "substance-painter-bridge"
DESIGNER = ROOT / "first-party" / "substance-designer-bridge"
JOB_ID = "0123456789abcdef01234567"
GAME = "orchard"


# ---------------------------------------------------------------- pictures

def png(width, height, channels, pixels, depth=8, filters=(0,)):
    """A PNG of 8 or 16 bits, each row filtered by the next of `filters`."""
    colour = {1: 0, 2: 4, 3: 2, 4: 6}[channels]
    step = channels * depth // 8
    stride = width * step
    if depth == 16:
        pixels = bytes(b for value in pixels for b in (value, value ^ 0x5A))
    raw, previous = b"", bytes(stride)
    for row in range(height):
        line = pixels[row * stride:(row + 1) * stride]
        kind = filters[row % len(filters)]
        out = bytearray(stride)
        for i in range(stride):
            left = line[i - step] if i >= step else 0
            up = previous[i]
            corner = previous[i - step] if i >= step else 0
            if kind == 0:
                guess = 0
            elif kind == 1:
                guess = left
            elif kind == 2:
                guess = up
            elif kind == 3:
                guess = (left + up) >> 1
            else:
                p = left + up - corner
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - corner)
                guess = left if pa <= pb and pa <= pc else (up if pb <= pc else corner)
            out[i] = (line[i] - guess) & 255
        raw += bytes([kind]) + bytes(out)
        previous = line

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    head = struct.pack(">IIBBBBB", width, height, depth, colour, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(raw))
            + chunk(b"IEND", b""))


def flat(width, height, colour):
    return png(width, height, len(colour), bytes(colour) * (width * height))


# ------------------------------------------------------------------ models

def model(materials=("Body",), uv=True, old_texture=True, extra_material=None):
    """A GLB triangle per material, each with POSITION, maybe TEXCOORD_0 and indices."""
    positions = struct.pack("<9f", 0, 0, 0, 1, 0, 0, 0, 1, 0)
    uvs = struct.pack("<6f", 0, 0, 1, 0, 0, 1)
    indices = struct.pack("<3H", 0, 1, 2) + b"\0\0"
    old = flat(2, 2, (9, 9, 9, 255))
    old += b"\0" * (-len(old) % 4)
    binary = positions + uvs + indices + old
    views = [{"buffer": 0, "byteOffset": 0, "byteLength": 36},
             {"buffer": 0, "byteOffset": 36, "byteLength": 24},
             {"buffer": 0, "byteOffset": 60, "byteLength": 6},
             {"buffer": 0, "byteOffset": 68, "byteLength": len(old)}]
    attributes = {"POSITION": 0}
    if uv:
        attributes["TEXCOORD_0"] = 1
    document = {
        "asset": {"version": "2.0", "generator": "test"},
        "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": "Crate", "extras": {"kept": True}}],
        "meshes": [{"primitives": [dict({"attributes": attributes, "indices": 2},
                                         **({"material": n} if materials else {}))
                                    for n in range(max(1, len(materials)))]}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3",
             "min": [0, 0, 0], "max": [1, 1, 0]},
            {"bufferView": 1, "componentType": 5126, "count": 3, "type": "VEC2"},
            {"bufferView": 2, "componentType": 5123, "count": 3, "type": "SCALAR"}],
        "bufferViews": views,
        "buffers": [{"byteLength": len(binary)}],
    }
    if materials:
        document["materials"] = [{"name": name, "pbrMetallicRoughness": {"metallicFactor": 0.2}}
                                 for name in materials]
        if old_texture:
            document["images"] = [{"bufferView": 3, "mimeType": "image/png"}]
            document["textures"] = [{"source": 0}]
            document["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"] = {"index": 0}
            document["materials"][0]["emissiveFactor"] = [1, 0, 0]
        if extra_material:
            document["materials"][0].update(extra_material)
    return pack(document, binary)


def pack(document, binary):
    text = json.dumps(document).encode()
    text += b" " * (-len(text) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(binary))
            + struct.pack("<I4s", len(text), b"JSON") + text
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def parse(data):
    length = struct.unpack("<I", data[12:16])[0]
    document = json.loads(data[20:20 + length])
    binary = data[20 + length + 8:]
    return document, binary


def image_bytes(document, binary, texture):
    view = document["bufferViews"][document["images"][document["textures"][texture]["source"]]["bufferView"]]
    start = view.get("byteOffset", 0)
    return binary[start:start + view["byteLength"]]


# ----------------------------------------------------------- module loading

def load(folder, *names):
    """Fresh copies of one plugin's helper modules, never another plugin's."""
    for name in list(sys.modules):
        if name.startswith("cashel_"):
            del sys.modules[name]
    sys.path.insert(0, str(folder))
    try:
        return [__import__(name) for name in names]
    finally:
        sys.path.remove(str(folder))


class Loop:
    """A stand-in for Qt: timers run in the order they were started."""

    def __init__(self):
        self.queue, self.quit, self.boxes = [], 0, []
        self.beats, self.leaving = [], []
        loop = self

        class QTimer:
            @staticmethod
            def singleShot(ms, then):
                # An open window's sign of life comes round for as long as it
                # is open: `beat` runs it when a test wants the next one.
                (loop.beats if ms == 5000 else loop.queue).append(then)

        class QMessageBox:
            Information = 1

            def __init__(self, _kind, _title, text):
                assert text == "", "the text is set once the box shows plain text"
                self.format = None

            def setTextFormat(self, kind):
                self.format = kind

            def setText(self, text):
                assert self.format == "plain", "a box may read tags in a name"
                loop.boxes.append(text)

            def setModal(self, _modal):
                pass

            def show(self):
                pass

        class QApplication:
            @staticmethod
            def instance():
                return QApplication

            aboutToQuit = types.SimpleNamespace(connect=lambda then: loop.leaving.append(then))

            @staticmethod
            def quit():
                loop.quit += 1

        core = types.ModuleType("PySide6.QtCore")
        core.QTimer, core.Qt = QTimer, types.SimpleNamespace(PlainText="plain")
        widgets = types.ModuleType("PySide6.QtWidgets")
        widgets.QMessageBox, widgets.QApplication = QMessageBox, QApplication
        self.modules = {"PySide6": types.ModuleType("PySide6"), "PySide6.QtCore": core,
                        "PySide6.QtWidgets": widgets}
        self.modules["PySide6"].QtCore, self.modules["PySide6"].QtWidgets = core, widgets

    def beat(self):
        beats, self.beats = self.beats, []
        for then in beats:
            then()

    def leave(self):
        """The person closes the app in the ordinary way."""
        for then in self.leaving:
            then()

    def run(self, most=500, strict=True):
        while self.queue and most:
            self.queue.pop(0)()
            most -= 1
        assert not (strict and self.queue), "the script kept starting timers"


class Job:
    """A Studio job folder and work folder, laid out as the Studio lays them."""

    def __init__(self, test, plugin, tool, way, arguments, data, content="c1"):
        self.root = Path(tempfile.mkdtemp())
        test.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        self.folder = self.root / "jobs" / JOB_ID
        self.work = self.root / "work" / plugin / GAME
        (self.folder / "out").mkdir(parents=True)
        (self.folder / "back").mkdir()
        self.work.mkdir(parents=True)
        self.root = self.root.resolve()
        self.folder, self.work = self.folder.resolve(), self.work.resolve()
        (self.folder / "out" / "crate.glb").write_bytes(data)
        self.write(plugin, tool, way, arguments, content)

    def write(self, plugin, tool, way, arguments, content="c1"):
        (self.folder / "job.json").write_text(json.dumps({
            "layout": 1, "job": JOB_ID, "plugin": plugin, "tool": tool, "game": GAME, "app": "x",
            "way": way, "arguments": arguments, "work": str(self.work),
            "objects": [{"kind": "model", "asset": "crate", "file": "out/crate.glb",
                         "back": "back/crate.glb", "link": f"{GAME}/crate", "name": "Crate",
                         "content": content}]}))

    def said(self):
        path = self.folder / "said.json"
        return json.loads(path.read_text()) if path.exists() else None

    def back(self):
        path = self.folder / "back" / "crate.glb"
        return path.read_bytes() if path.exists() else None


# ------------------------------------------------------------ stand-in Painter

class Painter:
    """A stand-in for Painter's Python API, with the parts the scripts use."""

    def __init__(self, loop, sets=("Body",), shelf=(), emissive=False, version=(10, 1, 0),
                 exported="Success", crawling=0, late=False):
        self.loop, self.sets, self.shelf, self.emissive = loop, list(sets), list(shelf), emissive
        # crawling: how many searches find nothing while Painter still reads its shelves.
        self.version, self.exported, self.crawling = version, exported, crawling
        self.late = late  # Painter reports a save only after everything waiting has run.
        self.handlers, self.calls, self.layers = {}, [], []
        self.path, self.open, self.unsaved = None, False, False
        self.modules = self.build()

    def person_opens(self, path, unsaved=False):
        """The person opens a project of their own in this window. Painter holds
        one project, so it closes the open one first."""
        if self.open:
            self.modules["substance_painter"].project.close()
        self.open, self.path, self.unsaved = True, path, unsaved
        self.emit("ProjectEditionEntered")

    def emit(self, kind, event=None):
        for handler in list(self.handlers.get(kind, [])):
            handler(event)

    def build(self):
        painter = self
        sp = types.ModuleType("substance_painter")
        mods = {name: types.ModuleType("substance_painter." + name) for name in (
            "application", "baking", "colormanagement", "event", "export", "layerstack",
            "logging", "project", "resource", "textureset")}
        for name, module in mods.items():
            setattr(sp, name, module)
        mods["application"].version_info = lambda: painter.version
        mods["logging"].warning = lambda _m: None
        mods["colormanagement"].Color = lambda *rgb: ("colour",) + tuple(rgb)

        event = mods["event"]
        for kind in ("ProjectSaved", "ProjectEditionEntered", "BakingProcessEnded", "ProjectAboutToClose"):
            setattr(event, kind, kind)

        class Dispatcher:
            @staticmethod
            def connect_strong(kind, handler):
                painter.handlers.setdefault(kind, []).append(handler)

            @staticmethod
            def disconnect(kind, handler):
                painter.handlers[kind].remove(handler)
        event.DISPATCHER = Dispatcher

        project = mods["project"]
        project.NormalMapFormat = types.SimpleNamespace(OpenGL="OpenGL")
        project.ProjectSaveMode = types.SimpleNamespace(Full="Full")
        project.Settings = lambda **settings: settings

        def create(mesh_file_path, settings):
            assert not painter.open, "Painter makes no project over an open one"
            painter.calls.append(("create", Path(mesh_file_path).name, settings))
            painter.open, painter.path = True, None

        def open_(path):
            painter.calls.append(("open", Path(path).name))
            painter.open, painter.path = True, path

        def save_as(path, _mode):
            Path(path).write_text("project")
            painter.path = path
            painter.calls.append(("save_as", Path(path).name))
            if not painter.late:
                painter.emit("ProjectSaved")

        def save_as_copy(path):
            Path(path).write_text("the person's paint")
            painter.calls.append(("copy", Path(path).name))

        def close():
            painter.calls.append(("close", painter.path and Path(painter.path).name))
            painter.emit("ProjectAboutToClose")
            painter.open = False
        project.save_as_copy, project.needs_saving = save_as_copy, lambda: painter.unsaved
        project.create, project.open, project.save_as, project.close = create, open_, save_as, close
        project.is_open = lambda: painter.open
        project.is_in_edition_state = lambda: painter.open
        project.file_path = lambda: painter.path

        textureset = mods["textureset"]
        textureset.MeshMapUsage = types.SimpleNamespace(
            AO="AO", Curvature="Curvature", WorldSpaceNormal="WSN", Position="Position", Thickness="Thickness")
        textureset.ChannelType = types.SimpleNamespace(BaseColor="BaseColor", Roughness="Roughness",
                                                       Metallic="Metallic")

        class Stack:
            def has_channel(self, _kind):
                return True

        class TextureSet:
            def __init__(self, name):
                self._name, self.baked = name, False

            def name(self):
                return self._name

            def get_stack(self):
                return Stack()

            def has_uv_tiles(self):
                return False

            def get_mesh_map_resource(self, _usage):
                return "ao" if self.baked else None
        painter.texture_sets = [TextureSet(name) for name in painter.sets]
        textureset.all_texture_sets = lambda: painter.texture_sets

        baking = mods["baking"]

        class Parameters:
            @staticmethod
            def from_texture_set(texture_set):
                return types.SimpleNamespace(set_enabled_bakers=lambda bakers: painter.calls.append(
                    ("bakers", texture_set.name(), tuple(bakers))))
        baking.BakingParameters = Parameters

        def bake_async(texture_set):
            texture_set.baked = True
            painter.loop.queue.append(lambda: painter.emit(
                "BakingProcessEnded", types.SimpleNamespace(status=types.SimpleNamespace(name="Success"))))
        baking.bake_async = bake_async

        layerstack = mods["layerstack"]
        layerstack.InsertPosition = types.SimpleNamespace(from_textureset_stack=lambda stack: "top")

        class Layer:
            def __init__(self, what):
                self.what, self.sources, self.active_channels = what, {}, set()
                painter.layers.append(self)

            def set_name(self, name):
                self.name = name

            def set_source(self, kind, value):
                self.sources[kind] = value
        layerstack.insert_smart_material = lambda _position, material: Layer(("smart", material))
        layerstack.insert_fill = lambda _position: Layer(("fill",))

        resource = mods["resource"]
        resource.Usage = types.SimpleNamespace(SMART_MATERIAL="smart")

        class Item:
            def __init__(self, name):
                self.name = name

            def usages(self):
                return ["smart"]

            def gui_name(self):
                return self.name

            def identifier(self):
                return "id:" + self.name
        def search(_query):
            painter.calls.append(("search",))
            if painter.crawling:
                painter.crawling -= 1
                return []
            return [Item(n) for n in painter.shelf]
        resource.search = search

        def export(config):
            folder = Path(config["exportPath"])
            presets = {p["name"]: p for p in config["exportPresets"]}
            textures = {}
            for entry in config["exportList"]:
                paths = []
                for item in presets[entry["exportPreset"]]["maps"]:
                    if item["fileName"].endswith("-emissive") and not painter.emissive:
                        continue
                    path = folder / (item["fileName"].replace("$textureSet", entry["rootPath"]) + ".png")
                    assert path.parent == folder and ".." not in path.name, "written outside the job"
                    path.write_bytes(flat(4, 4, (200, 60, 30)))
                    paths.append(str(path))
                textures[(entry["rootPath"], "")] = paths
            painter.calls.append(("export", sorted(presets)))
            return types.SimpleNamespace(status=types.SimpleNamespace(name=painter.exported), textures=textures)
        mods["export"].export_project_textures = export

        modules = {"substance_painter": sp}
        modules.update({"substance_painter." + name: module for name, module in mods.items()})
        return modules


def run_script(test, path, job, standin, loop, settings=None, most=500, strict=True):
    """Run one tool script as the app would. The stand-ins stay in place until
    the test ends, so the test can go on to save in the app."""
    env = {"CASHEL_BRIDGE_JOB": str(job.folder), "CASHEL_BRIDGE_PLUGIN": str(path.parent.parent),
           "CASHEL_BRIDGE_SCRIPT": str(path)}
    env.update(settings or {})
    saved_env = {key: os.environ.get(key) for key in env}
    saved_modules = {key: sys.modules.get(key) for key in list(standin) + list(loop.modules)}

    def restore():
        for key, value in saved_env.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
        for key, value in saved_modules.items():
            if value is None:
                sys.modules.pop(key, None)
            else:
                sys.modules[key] = value
    test.addCleanup(restore)
    saved_path = list(sys.path)
    os.environ.update(env)
    sys.modules.update(standin)
    sys.modules.update(loop.modules)
    for name in list(sys.modules):
        if name.startswith("cashel_"):
            del sys.modules[name]
    try:
        runpy.run_path(str(path), run_name="__main__")
        loop.run(most, strict)
    finally:
        sys.path[:] = saved_path
        sys.dont_write_bytecode = True


# ----------------------------------------------------------- stand-in Designer

class Value:
    def __init__(self, kind, inner):
        self.kind, self.inner = kind, inner

    def get(self):
        return self.inner

    def getType(self):
        return types.SimpleNamespace(getId=lambda: self.kind)


class Designer:
    """A stand-in for Designer's Python API. Packages are JSON files."""

    def __init__(self, loop, callback=True, version="12.1.0"):
        self.loop, self.opened, self.calls, self.version = loop, [], [], version
        self.callbacks = []
        self.callback = callback
        self.modules = self.build()

    def build(self):
        designer = self

        class Prop:
            def __init__(self, identifier, kind, label=None):
                self.identifier, self.kind, self.label = identifier, kind, label

            def getId(self):
                return self.identifier

            def getLabel(self):
                return self.label

            def getType(self):
                return types.SimpleNamespace(getId=lambda: self.kind)

            def isReadOnly(self):
                return False

        class Texture:
            def __init__(self, rgb):
                self.rgb = rgb

            def save(self, path):
                Path(path).write_bytes(png(4, 4, 3, bytes(round(c * 255) for c in self.rgb) * 16,
                                           filters=(0, 1, 2, 4)))

        class Node:
            def __init__(self, graph, definition):
                self.graph, self.definition = graph, definition
                self.colour, self.annotations, self.source = None, {}, None

            def setPosition(self, _position):
                pass

            def setInputPropertyValueFromId(self, _identifier, value):
                colour = value.get()
                self.colour = (colour.r, colour.g, colour.b)

            def setAnnotationPropertyValueFromId(self, key, value):
                self.annotations[key] = value

            def getAnnotationPropertyValueFromId(self, key):
                return self.annotations[key]

            def newPropertyConnectionFromId(self, _out, other, _in):
                other.source = self

            def getProperties(self, category):
                return [Prop("output", "SDTexture")] if category == "output" else []

            def getPropertyValue(self, _prop):
                return Value("SDTexture", self.graph.computed.get(id(self)))

        class Graph:
            def __init__(self, package):
                self.package, self.identifier, self.nodes = package, None, []
                self.inputs, self.values, self.computed, self.size = {}, {}, {}, None
                package.graphs.append(self)

            def getClassName(self):
                return "SDSBSCompGraph"

            def setIdentifier(self, identifier):
                self.identifier = identifier

            def getIdentifier(self):
                return self.identifier

            def newNode(self, definition):
                node = Node(self, definition)
                self.nodes.append(node)
                return node

            def getOutputNodes(self):
                return [n for n in self.nodes if n.definition == "sbs::compositing::output"]

            def getProperties(self, _category):
                return [Prop("$outputsize", "int2")] + list(self.inputs.values())

            def getPropertyFromId(self, identifier, _category):
                return Prop(identifier, "int2")

            def setPropertyInheritanceMethod(self, _prop, _method):
                pass

            def setInputPropertyValueFromId(self, identifier, value):
                self.size = (value.get().x, value.get().y)

            def setPropertyValue(self, prop, value):
                assert value.kind == prop.kind, (value.kind, prop.kind)
                self.values[prop.identifier] = value

            def getPropertyValue(self, prop):
                return self.values.get(prop.identifier)

            def compute(self):
                designer.calls.append(("compute", self.identifier, self.size))
                for node in self.getOutputNodes():
                    rgb = node.source.colour
                    usage = node.annotations["identifier"].get()
                    if usage in self.values:
                        grey = self.values[usage].get()
                        rgb = (grey, grey, grey)
                    self.computed[id(node)] = Texture(rgb)

            def dump(self):
                return {"identifier": self.identifier,
                        "outputs": [{"usage": n.annotations["identifier"].get(), "colour": n.source.colour}
                                    for n in self.getOutputNodes()],
                        "inputs": {k: [p.kind, p.label] for k, p in self.inputs.items()},
                        "values": {k: [v.kind, v.get() if isinstance(v.get(), (bool, int, float, str))
                                       else vars(v.get())] for k, v in self.values.items()}}

        class Package:
            def __init__(self):
                self.graphs, self.path = [], None

            def getFilePath(self):
                return self.path

            def getChildrenResources(self, _recursive):
                return list(self.graphs)

        def restore(path):
            package = Package()
            package.path = path
            for saved in json.loads(Path(path).read_text())["graphs"]:
                graph = Graph(package)
                graph.identifier = saved["identifier"]
                for output in saved["outputs"]:
                    uniform = graph.newNode("sbs::compositing::uniform")
                    uniform.colour = tuple(output["colour"])
                    out = graph.newNode("sbs::compositing::output")
                    out.annotations["identifier"] = Value("string", output["usage"])
                    out.source = uniform
                graph.inputs = {k: Prop(k, kind, label) for k, (kind, label) in saved["inputs"].items()}
                graph.values = {k: Value(kind, v) for k, (kind, v) in saved["values"].items()}
            return package

        def save(package, path):
            Path(path).write_text(json.dumps({"graphs": [g.dump() for g in package.graphs]}))
            package.path = path
            for callback in designer.callbacks:
                callback(path)

        class Manager:
            def newUserPackage(self):
                designer.opened.append(Package())
                return designer.opened[-1]

            def loadUserPackage(self, path):
                designer.calls.append(("load", Path(path).name))
                designer.opened.append(restore(path))
                return designer.opened[-1]

            def savePackageAs(self, package, path):
                save(package, path)

            def savePackage(self, package):
                save(package, package.path)

            def getUserPackages(self):
                return list(designer.opened)

            def unloadUserPackage(self, package):
                designer.calls.append(("unload",))

        manager = Manager()

        class Ui:
            def openResourceInEditor(self, graph):
                designer.calls.append(("editor", graph.identifier))

        class App:
            def getVersion(self):
                return designer.version

            def getPackageMgr(self):
                return manager

            def getUIMgr(self):
                return Ui()

        app = App()
        if self.callback:
            app.registerAfterFileSavedCallback = lambda callback: designer.callbacks.append(callback) or 1
        designer.app, designer.Graph, designer.Package, designer.Prop = app, Graph, Package, Prop
        designer.save = save

        sd = types.ModuleType("sd")
        sd.getContext = lambda: types.SimpleNamespace(getSDApplication=lambda: app)
        api = types.ModuleType("sd.api")
        sd.api = api
        modules = {"sd": sd, "sd.api": api}

        def module(name, **names):
            made = types.ModuleType("sd.api." + name)
            made.__dict__.update(names)
            modules["sd.api." + name] = made
            return made

        def vector(*keys):
            return lambda *values: types.SimpleNamespace(**dict(zip(keys, values)))

        base = module("sdbasetypes", ColorRGBA=vector("r", "g", "b", "a"), float2=vector("x", "y"),
                      float3=vector("x", "y", "z"), float4=vector("x", "y", "z", "w"),
                      int2=vector("x", "y"), int3=vector("x", "y", "z"), int4=vector("x", "y", "z", "w"))
        api.sdbasetypes = base
        module("sdproperty", SDPropertyCategory=types.SimpleNamespace(Input="input", Output="output"),
               SDPropertyInheritanceMethod=types.SimpleNamespace(Absolute="absolute"))
        sbs = module("sbs")
        module("sbs.sdsbscompgraph", SDSBSCompGraph=types.SimpleNamespace(sNew=Graph))
        sbs.sdsbscompgraph = modules["sd.api.sbs.sdsbscompgraph"]
        module("sdtypeusage", SDTypeUsage=types.SimpleNamespace(sNew=lambda: "usage"))

        class Array:
            def __init__(self, _kind, _size):
                self.items = []

            def pushBack(self, item):
                self.items.append(item)

            def getSize(self):
                return len(self.items)

            def getItem(self, index):
                return self.items[index]
        module("sdvaluearray", SDValueArray=types.SimpleNamespace(sNew=Array))
        module("sdvalueusage",
               SDUsage=types.SimpleNamespace(sNew=lambda name, channels, space: types.SimpleNamespace(
                   getName=lambda: name)),
               SDValueUsage=types.SimpleNamespace(sNew=lambda usage: Value("usage", usage)))
        for kind in ("ColorRGBA", "string", "bool", "float", "int", "float2", "float3", "float4",
                     "int2", "int3", "int4"):
            maker = f"SDValue{kind[0].upper()}{kind[1:]}"
            module(f"sdvalue{kind.lower()}",
                   **{maker: types.SimpleNamespace(sNew=lambda inner, kind=kind: Value(kind, inner))})
        return modules


# -------------------------------------------------------------------- tests

class SharedCode(unittest.TestCase):
    def test_both_plugins_carry_the_same_model_rewriter(self):
        self.assertEqual((PAINTER / "painter" / "cashel_glb.py").read_bytes(),
                         (DESIGNER / "designer" / "cashel_glb.py").read_bytes())

    def test_the_job_helpers_differ_only_in_their_names(self):
        def masked(path, slug, app):
            text = path.read_text()
            return (text.replace(slug, "SLUG").replace(f'EDIT = "edit_in_{app}"', 'EDIT = "EDIT"')
                    .replace(app.capitalize(), "APP"))
        self.assertEqual(masked(PAINTER / "painter" / "cashel_job.py", "substance-painter-bridge", "painter"),
                         masked(DESIGNER / "designer" / "cashel_job.py", "substance-designer-bridge", "designer"))

    def test_the_adapters_and_manifests_name_their_own_scripts(self):
        painter = json.loads((PAINTER / "painter" / "bridge.json").read_text())
        self.assertEqual(painter["loads_from"], {"setting": "SUBSTANCE_PAINTER_PLUGINS_PATH",
                                                 "folder": "painter/loader"})
        self.assertEqual(painter["job"], [])
        designer = json.loads((DESIGNER / "designer" / "bridge.json").read_text())
        self.assertEqual(designer["job"], ["--startup-script", "${script}"])
        self.assertNotIn("loads_from", designer)
        for folder in (PAINTER, DESIGNER):
            manifest = json.loads((folder / "cashel-plugin.json").read_text())
            for part in manifest["studio_parts"]:
                for key in ("script", "adapter", "input"):
                    if key in part:
                        self.assertTrue((folder / part[key]).is_file(), part[key])
                if part["kind"] == "tool":
                    schema = json.loads((folder / part["input"]).read_text())
                    self.assertFalse(schema["additionalProperties"])
                    self.assertIn("asset", schema["properties"])
            calls = [p for p in (folder / "docs").glob("*.md") if "cashel-call" in p.read_text()]
            tools = {p["id"] for p in manifest["studio_parts"] if p["kind"] == "tool"}
            named = {json.loads(p.read_text().split("```cashel-call")[1].split("```")[0])["tool"]
                     for p in calls}
            self.assertTrue(named <= tools)


class ModelRewriter(unittest.TestCase):
    def setUp(self):
        self.glb, self.job = load(PAINTER / "painter", "cashel_glb", "cashel_job")

    def maps(self, *slots):
        return {slot: flat(2, 2, (10 * n, 20, 30)) for n, slot in enumerate(slots)}

    def test_new_maps_replace_the_old_and_keep_the_rest(self):
        data = self.glb.retexture(model(extra_material={
            "extensions": {"KHR_materials_pbrSpecularGlossiness": {}}}), {0: self.maps("base", "orm", "normal")})
        document, binary = parse(data)
        self.assertEqual(document["nodes"][0]["extras"], {"kept": True})
        self.assertIn(len(binary) - document["buffers"][0]["byteLength"], range(4))
        material = document["materials"][0]
        pbr = material["pbrMetallicRoughness"]
        self.assertEqual((pbr["metallicFactor"], pbr["roughnessFactor"]), (1, 1))
        self.assertEqual(pbr["metallicRoughnessTexture"], material["occlusionTexture"])
        self.assertNotIn("emissiveFactor", material)
        self.assertNotIn("KHR_materials_pbrSpecularGlossiness", material.get("extensions", {}))
        self.assertEqual(len(document["images"]), 3)  # The old picture is gone.
        self.assertEqual(image_bytes(document, binary, pbr["baseColorTexture"]["index"]),
                         self.maps("base")["base"])
        path = Path(tempfile.mkdtemp()) / "model.glb"
        self.addCleanup(shutil.rmtree, path.parent)
        path.write_bytes(data)
        self.job.check_glb(str(path))

    def test_shape_ignores_maps_and_sees_geometry(self):
        before = model()
        after = self.glb.retexture(before, {0: self.maps("base", "mr")})
        self.assertEqual(self.glb.shape(before), self.glb.shape(after))
        moved = bytearray(before)
        at = before.index(b"BIN\0") + 4
        moved[at:at + 4] = struct.pack("<f", 0.5)
        self.assertNotEqual(self.glb.shape(before), self.glb.shape(bytes(moved)))

    def test_every_material_gets_its_own_maps(self):
        data = self.glb.retexture(model(("Wood", "Metal"), old_texture=False),
                                  {0: self.maps("base"), 1: self.maps("base", "mr")})
        document, _ = parse(data)
        self.assertNotIn("metallicRoughnessTexture", document["materials"][0]["pbrMetallicRoughness"])
        self.assertIn("metallicRoughnessTexture", document["materials"][1]["pbrMetallicRoughness"])
        self.assertEqual(self.glb.materials(document), ["Wood", "Metal"])

    def test_a_model_with_no_material_gets_one(self):
        source, _ = parse(model(materials=()))
        self.assertEqual(self.glb.materials(source), ["Material"])
        document, _ = parse(self.glb.retexture(model(materials=()), {0: self.maps("base")}))
        self.assertEqual(len(document["materials"]), 1)
        self.assertEqual(document["meshes"][0]["primitives"][0]["material"], 0)

    def test_a_model_made_to_fill_the_memory_stays_small(self):
        document, binary = parse(model())
        # Many views and lists over the same bytes: each alone is allowed.
        crowded = json.loads(json.dumps(document))
        crowded["bufferViews"] += [{"buffer": 0, "byteLength": len(binary)} for _ in range(300)]
        data = self.glb.retexture(pack(crowded, binary), {0: self.maps("base")})
        self.assertLess(len(data), 3 * len(pack(crowded, binary)))
        after, _ = parse(data)
        self.assertEqual(after["bufferViews"][0], document["bufferViews"][0])
        busy = json.loads(json.dumps(document))
        accessor = busy["accessors"][busy["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
        part = busy["meshes"][0]["primitives"][0]
        for _ in range(2000):
            busy["accessors"].append(dict(accessor))
            busy["meshes"][0]["primitives"].append(
                dict(part, attributes=dict(part["attributes"], POSITION=len(busy["accessors"]) - 1)))
        with self.assertRaisesRegex(self.glb.GlbProblem, "too many times over"):
            self.glb.shape(pack(busy, binary))
        # Parts that share one list read it once.
        shared = json.loads(json.dumps(document))
        shared["meshes"][0]["primitives"] = [part] * 2000
        self.glb.shape(pack(shared, binary))

    def test_accessors_that_reach_past_the_data_are_refused(self):
        document, binary = parse(model())
        for change in ({"count": 10 ** 9}, {"count": -1}, {"count": 1.5}, {"byteOffset": -4},
                       {"byteOffset": 10 ** 9}):
            broken = json.loads(json.dumps(document))
            broken["accessors"][0].update(change)
            with self.assertRaises(self.glb.GlbProblem):
                self.glb.shape(pack(broken, binary))
        for stride in (-12, 4, 300):
            broken = json.loads(json.dumps(document))
            broken["bufferViews"][broken["accessors"][0]["bufferView"]]["byteStride"] = stride
            with self.assertRaises(self.glb.GlbProblem):
                self.glb.shape(pack(broken, binary))

    def test_refusals_are_plain(self):
        with self.assertRaisesRegex(self.glb.GlbProblem, "no UV map"):
            self.glb.retexture(model(uv=False), {0: self.maps("base")})
        with self.assertRaises(self.glb.GlbProblem):
            self.glb.retexture(model(), {0: self.maps("base", "orm", "mr")})
        with self.assertRaises(self.glb.GlbProblem):
            self.glb.read(b"not a model")


class PictureReader(unittest.TestCase):
    def setUp(self):
        (self.png,) = load(DESIGNER / "designer", "cashel_png")

    def test_every_filter_depth_and_colour_type_reads_back(self):
        for channels in (1, 2, 3, 4):
            pixels = bytes((x * 37 + y * 11 + c * 5) & 255 for y in range(5) for x in range(6)
                           for c in range(channels))
            for depth in (8, 16):
                for filters in ((0,), (1,), (2,), (3,), (4,), (0, 1, 2, 3, 4)):
                    picture = self.png.read(png(6, 5, channels, pixels, depth, filters))
                    self.assertEqual((picture.width, picture.height, picture.channels), (6, 5, channels))
                    self.assertEqual(picture.pixels, pixels, (channels, depth, filters))

    def test_packing_is_the_way_gltf_reads_it(self):
        rough = self.png.read(flat(2, 2, (100,)))
        metal = self.png.read(flat(2, 2, (200,)))
        ao = self.png.read(flat(2, 2, (50,)))
        self.assertEqual(self.png.read(self.png.packed(rough, metal, ao)).pixels[:3], bytes([50, 100, 200]))
        self.assertEqual(self.png.read(self.png.packed(rough, None)).pixels[:3], bytes([255, 100, 0]))
        normal = self.png.read(flat(2, 2, (128, 40, 255)))
        self.assertEqual(self.png.read(self.png.normal(normal, True)).pixels[:3], bytes([128, 215, 255]))
        self.assertEqual(self.png.read(self.png.normal(normal, False)).pixels[:3], bytes([128, 40, 255]))
        solid = self.png.read(self.png.colour(self.png.read(flat(2, 2, (1, 2, 3, 255)))))
        self.assertEqual(solid.channels, 3)
        clear = self.png.read(self.png.colour(self.png.read(flat(2, 2, (1, 2, 3, 9)))))
        self.assertEqual(clear.channels, 4)

    def test_mixed_sizes_and_broken_pictures_are_refused(self):
        with self.assertRaisesRegex(self.png.PngProblem, "different sizes"):
            self.png.packed(self.png.read(flat(2, 2, (1,))), self.png.read(flat(4, 4, (1,))))
        with self.assertRaises(self.png.PngProblem):
            self.png.read(flat(2, 2, (1, 2, 3))[:-20])


class PainterLoader(unittest.TestCase):
    def setUp(self):
        self.loader = runpy.run_path(str(PAINTER / "painter" / "loader" / "startup" / "cashel_bridge.py"))
        self.saved = {k: os.environ.get(k) for k in ("CASHEL_BRIDGE_PLUGIN", "CASHEL_BRIDGE_SCRIPT",
                                                     "CASHEL_BRIDGE_JOB")}
        self.addCleanup(self.restore)

    def restore(self):
        for key, value in self.saved.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value

    def named(self, script, plugin=str(PAINTER), job="/tmp/job"):
        os.environ.update({"CASHEL_BRIDGE_PLUGIN": plugin, "CASHEL_BRIDGE_SCRIPT": script,
                           "CASHEL_BRIDGE_JOB": job})
        return self.loader["job_script"]()

    def test_only_the_bridges_own_tool_scripts_run(self):
        scripts = PAINTER / "painter"
        self.assertEqual(self.named(str(scripts / "edit.py")), os.path.realpath(scripts / "edit.py"))
        refused = [str(scripts / "cashel_job.py"), str(scripts / "bridge.json"),
                   str(scripts / "loader" / "startup" / "cashel_bridge.py"), str(scripts / "missing.py"),
                   str(scripts / ".." / "painter" / ".." / "README.md"), "painter/edit.py",
                   str(DESIGNER / "designer" / "edit.py")]
        for script in refused:
            self.assertIsNone(self.named(script), script)
        self.assertIsNone(self.named(str(scripts / "edit.py"), plugin="relative"))
        os.environ.pop("CASHEL_BRIDGE_JOB")
        self.assertIsNone(self.loader["job_script"]())

    def test_a_link_out_of_the_folder_is_refused(self):
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder)
        (folder / "painter").mkdir()
        outside = folder / "evil.py"
        outside.write_text("raise SystemExit")
        (folder / "painter" / "evil.py").symlink_to(outside)
        self.assertIsNone(self.named(str(folder / "painter" / "evil.py"), plugin=str(folder)))

    def test_a_setting_naming_another_folder_runs_nothing(self):
        # The folder is the loader's own, never what a setting says.
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder)
        (folder / "painter").mkdir()
        (folder / "painter" / "edit.py").write_text("raise SystemExit")
        self.assertIsNone(self.named(str(folder / "painter" / "edit.py"), plugin=str(folder)))
        self.assertIsNone(self.named(str(folder / "painter" / "edit.py")))


class PainterTools(unittest.TestCase):
    PLUGIN = "cashel.substance-painter-bridge"

    def run_tool(self, tool, way, arguments, data=None, job=None, **painter):
        job = job or Job(self, self.PLUGIN, tool, way, arguments, data or model())
        loop = Loop()
        standin = Painter(loop, **painter)
        script = PAINTER / "painter" / ("edit.py" if tool == "edit_in_painter" else "texture.py")
        run_script(self, script, job, standin.modules, loop)
        return job, standin, loop

    def test_a_plain_fill_comes_back_on_the_same_model(self):
        job, painter, loop = self.run_tool("texture_model", "job", {"base_colour": "#C0201C",
                                                                    "roughness": 0.2, "size": 512})
        said = job.said()
        self.assertIn("textured with a plain fill at 512 pixels", said["says"])
        document, _ = parse(job.back())
        pbr = document["materials"][0]["pbrMetallicRoughness"]
        self.assertIn("baseColorTexture", pbr)
        self.assertIn("occlusionTexture", document["materials"][0])  # Baked AO.
        fill = painter.layers[0]
        self.assertEqual(fill.sources["BaseColor"][1:], (192 / 255, 32 / 255, 28 / 255))
        self.assertTrue((job.work / "crate.spp").is_file())
        self.assertTrue((job.work / "crate.shape.json").is_file())
        self.assertEqual(loop.quit, 1)
        self.assertFalse(list(job.folder.glob("painting")) + list(job.folder.glob("saving-*")))

    def test_a_smart_material_is_found_by_one_word(self):
        shelf = ("Rust Fine", "Wood Walnut Plain", "Wood Oak")
        job, painter, _ = self.run_tool("texture_model", "job", {"smart_material": "walnut", "bake": False},
                                        shelf=shelf)
        self.assertIn("smart material walnut", job.said()["says"])
        self.assertEqual(painter.layers[0].what, ("smart", "id:Wood Walnut Plain"))
        self.assertNotIn("occlusionTexture", parse(job.back())[0]["materials"][0])
        job, _, _ = self.run_tool("texture_model", "job", {"smart_material": "wood"}, shelf=shelf)
        self.assertIn("Wood Oak, Wood Walnut Plain", job.said()["problem"])
        self.assertIsNone(job.back())

    def test_a_smart_material_is_looked_for_while_painter_reads_its_shelves(self):
        shelf = ("Steel Painted Worn",)
        job, painter, _ = self.run_tool("texture_model", "job", {"smart_material": "steel", "bake": False},
                                        shelf=shelf, crawling=4)
        self.assertIn("smart material steel", job.said()["says"])
        self.assertEqual(painter.layers[0].what, ("smart", "id:Steel Painted Worn"))
        job, painter, loop = self.run_tool("texture_model", "job", {"smart_material": "brass", "bake": False},
                                           shelf=shelf)
        self.assertIn("no smart material whose name holds brass", job.said()["problem"])
        self.assertIsNone(job.back())
        self.assertEqual(loop.quit, 1)
        self.assertLess(len([c for c in painter.calls if c == ("search",)]), 20)

    def test_an_older_painter_is_told_it_is_too_old_and_closes(self):
        for version in ((9, 4, 0), "broken"):
            job, painter, loop = self.run_tool("texture_model", "job", {}, version=version)
            self.assertIn("needs Painter 10.0 or newer", job.said()["problem"])
            self.assertEqual([c for c in painter.calls if c[0] == "create"], [])
            self.assertEqual(loop.quit, 1)
        job, _, loop = self.run_tool("edit_in_painter", "open", {}, version=(9, 1, 0))
        self.assertIn("needs Painter 10.0 or newer", loop.boxes[-1])

    def test_an_export_with_warnings_still_comes_back(self):
        job, _, _ = self.run_tool("texture_model", "job", {"bake": False}, exported="Warning")
        self.assertIn("textured with", job.said()["says"])
        job, _, _ = self.run_tool("texture_model", "job", {"bake": False}, exported="Error")
        self.assertIn("problem", job.said())
        self.assertIsNone(job.back())

    def test_wrong_arguments_and_texture_sets_say_why(self):
        job, _, loop = self.run_tool("texture_model", "job", {"size": 300})
        self.assertIn("Choose size", job.said()["problem"])
        self.assertEqual(loop.quit, 1)
        job, _, _ = self.run_tool("texture_model", "job", {}, data=model(("A", "B")), sets=("A", "Z"))
        self.assertIn("matches no material", job.said()["problem"])

    def test_a_material_name_never_leads_to_another_folder(self):
        names = ("Body", "../../up", "C:\\x", "$project")
        job, painter, _ = self.run_tool("texture_model", "job", {"bake": False}, data=model(names), sets=names)
        self.assertIn("on 4 materials", job.said()["says"])
        for material in parse(job.back())[0]["materials"]:
            self.assertIn("baseColorTexture", material["pbrMetallicRoughness"])
        (painting,) = load(PAINTER / "painter", "cashel_painter")
        for name in ("Body", "Metal (old) #2", "Bark.001", "Señal"):
            self.assertEqual(painting.file_name(3, name), "$textureSet")
        for name in ("a/b", "a\\b", "a:b", "..", ".x", "a..b", "$mesh", "x" * 101, "a\nb"):
            self.assertEqual(painting.file_name(3, name), "cashel-set-3")

    def test_the_first_save_sends_nothing_however_late_painter_reports_it(self):
        job = Job(self, self.PLUGIN, "edit_in_painter", "open", {}, model())
        loop = Loop()
        painter = Painter(loop, late=True)
        held = []
        timer = loop.modules["PySide6.QtCore"].QTimer
        timer.singleShot = staticmethod(
            lambda ms, then: (held if ms > 30000 else loop.beats if ms == 5000 else loop.queue).append(then))
        run_script(self, PAINTER / "painter" / "edit.py", job, painter.modules, loop)
        painter.emit("ProjectSaved")  # The plugin's own save, at last.
        self.assertIsNone(job.back())
        painter.emit("ProjectSaved")
        self.assertIsNotNone(job.back())
        self.assertEqual(len(held), 1)
        # A first save Painter never reports can't swallow the person's for long.
        job = Job(self, self.PLUGIN, "edit_in_painter", "open", {}, model())
        painter = Painter(loop, late=True)
        run_script(self, PAINTER / "painter" / "edit.py", job, painter.modules, loop)
        held.pop()()
        painter.emit("ProjectSaved")
        self.assertIsNotNone(job.back())

    def test_painting_sends_each_save_and_keeps_the_project(self):
        job, painter, loop = self.run_tool("edit_in_painter", "open", {})
        self.assertIsNone(job.back())  # The plugin's own first save sends nothing.
        self.assertEqual([c[0] for c in painter.calls][:2], ["create", "save_as"])
        painter.emit("ProjectSaved")
        self.assertIn("baseColorTexture", parse(job.back())[0]["materials"][0]["pbrMetallicRoughness"])
        self.assertIn("Handed Crate to Studio", loop.boxes[-1])
        painter.path = str(job.work / "other.spp")
        painter.emit("ProjectSaved")
        self.assertIn("separate", loop.boxes[-1])

        # Next time the same shape opens the same project, though its maps changed.
        job.write(self.PLUGIN, "edit_in_painter", "open", {}, content="c2")
        (job.folder / "out" / "crate.glb").write_bytes(job.back())
        _, painter, _ = self.run_tool("edit_in_painter", "open", {}, job=job)
        self.assertEqual(painter.calls[0], ("open", "crate.spp"))

        # A new shape gets a new project and keeps the old one beside it.
        job.write(self.PLUGIN, "edit_in_painter", "open", {}, content="c3")
        moved = bytearray(model())
        at = moved.index(b"BIN\0") + 4
        moved[at:at + 4] = struct.pack("<f", 0.5)
        (job.folder / "out" / "crate.glb").write_bytes(bytes(moved))
        _, painter, loop = self.run_tool("edit_in_painter", "open", {}, job=job)
        self.assertEqual(painter.calls[0][0], "create")
        self.assertTrue((job.work / f"crate-previous-{JOB_ID}.spp").is_file())
        self.assertIn("shape changed", loop.boxes[0])

    def test_a_project_open_in_a_window_is_never_swapped_or_opened_twice(self):
        job, painter, loop = self.run_tool("edit_in_painter", "open", {})
        note = job.work / "crate.open.json"
        project = job.work / "crate.spp"
        self.assertEqual(json.loads(note.read_text())["job"], JOB_ID)
        # Saved elsewhere, the project is no longer the linked one.
        painter.path = str(job.work / "other.spp")
        loop.beat()
        self.assertFalse(note.exists())
        painter.path = str(project)
        loop.beat()
        self.assertTrue(note.exists())
        loop.leave()
        self.assertFalse(note.exists())

        other = "f" * 24
        for tool, way in (("texture_model", "job"), ("edit_in_painter", "open")):
            for age, runs in ((0, False), (60, False), (180, True)):
                with self.subTest(tool=tool, age=age):
                    project.write_text("the person's paint")
                    note.write_text(json.dumps({"job": other, "at": time.time() - age}))
                    job.write(self.PLUGIN, tool, way, {"bake": False} if way == "job" else {})
                    (job.folder / "said.json").unlink(missing_ok=True)
                    _, painter, loop = self.run_tool(tool, way, {}, job=job)
                    self.assertEqual(bool(painter.calls), runs)
                    if not runs:
                        said = job.said()["problem"] if way == "job" else loop.boxes[-1]
                        self.assertIn("still open in another Painter window", said)
                        self.assertEqual(project.read_text(), "the person's paint")
                        self.assertEqual(json.loads(note.read_text())["job"], other)
                    for old in job.work.glob("*-previous-*"):
                        old.unlink()

    def test_a_window_opened_while_a_job_runs_keeps_its_project(self):
        job = Job(self, self.PLUGIN, "texture_model", "job", {"bake": False}, model())
        project, note = job.work / "crate.spp", job.work / "crate.open.json"
        loop = Loop()
        painter = Painter(loop)
        create = painter.modules["substance_painter"].project.create

        def created(**given):
            create(**given)
            project.write_text("the person's paint")
            note.write_text(json.dumps({"job": "f" * 24, "at": time.time()}))
        painter.modules["substance_painter"].project.create = created
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertIn("still open", job.said()["problem"])
        self.assertIsNone(job.back())
        self.assertEqual(project.read_text(), "the person's paint")

    def swapped(self, at, path=None, unsaved=True, change=None, **arguments):
        """A job during which the person opens a project of their own in its window."""
        job = Job(self, self.PLUGIN, "texture_model", "job", arguments, model())
        earlier = job.work / "crate.spp"
        earlier.write_text("the person's paint")
        loop = Loop()
        painter = Painter(loop, shelf=("Steel",))
        own = painter.modules["substance_painter"]
        if change is not None:
            change(painter, own)
        where, name = at
        real = getattr(getattr(own, where), name)

        def meanwhile(*given, **named):
            made = real(*given, **named)
            if not painter.calls or painter.calls[-1] != ("theirs",):
                painter.calls.append(("theirs",))
                loop.queue.insert(0, lambda: painter.person_opens(path and path(job), unsaved))
            return made
        setattr(getattr(own, where), name, meanwhile)
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertIsNone(job.back())
        self.assertEqual(earlier.read_text(), "the person's paint")
        self.assertEqual(list(job.work.glob("*-previous-*")), [])
        return job, painter, loop, job.work / f"your-project-{JOB_ID}.spp"

    def test_a_project_the_person_opens_in_a_job_s_window_is_kept(self):
        # With and without the close event, and while the maps are baked.
        def silent(_painter, own):
            del own.event.ProjectAboutToClose
        theirs = {"unsaved": lambda job: None, "saved": lambda job: str(job.root / "mine.spp"),
                  "the model's own": lambda job: str(job.work / "crate.spp")}
        for what, path in theirs.items():
            for change in (None, silent):
                for at, arguments in ((("project", "create"), {"bake": False}), (("baking", "bake_async"), {})):
                    if what == "unsaved" and change is silent:
                        continue  # Only the event tells one new project from another.
                    with self.subTest(what=what, silent=change is not None, at=at):
                        job, painter, loop, kept = self.swapped(at, path, change=change, **arguments)
                        said = job.said()["problem"]
                        self.assertIn("another one was opened in its window, so nothing was changed", said)
                        self.assertIn(kept.name, said)
                        self.assertNotIn(str(job.root), said)
                        self.assertEqual(kept.read_text(), "the person's paint")
                        self.assertNotIn("export", [c[0] for c in painter.calls])
                        self.assertEqual(loop.quit, 1)

    def test_a_person_s_project_with_nothing_to_save_leaves_no_copy(self):
        job, _, loop, kept = self.swapped(("project", "create"), lambda job: str(job.root / "mine.spp"),
                                          unsaved=False, bake=False)
        self.assertNotIn("kept as", job.said()["problem"])
        self.assertFalse(kept.exists())
        self.assertEqual(loop.quit, 1)

    def test_a_person_s_project_that_cannot_be_kept_stays_open(self):
        def full(_painter, own):
            def fails(_path):
                raise RuntimeError("Failed to save copy")
            own.project.save_as_copy = fails
        job, painter, loop, kept = self.swapped(("project", "create"), change=full, bake=False)
        self.assertIn("nothing was changed", job.said()["problem"])
        self.assertEqual(loop.quit, 0)
        self.assertTrue(painter.open)
        self.assertIn("Save your own project now", loop.boxes[-1])

    def test_a_project_open_before_the_job_starts_is_left_alone(self):
        job = Job(self, self.PLUGIN, "texture_model", "job", {"bake": False}, model())
        loop = Loop()
        painter = Painter(loop)
        painter.person_opens(None, unsaved=True)
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertIn(f"your-project-{JOB_ID}.spp", job.said()["problem"])
        self.assertNotIn("create", [c[0] for c in painter.calls])
        self.assertTrue((job.work / f"your-project-{JOB_ID}.spp").is_file())

    def test_a_job_script_run_in_the_painting_window_changes_nothing(self):
        job, _, _ = self.run_tool("edit_in_painter", "open", {})
        loop = Loop()
        painter = Painter(loop)
        painter.person_opens(str(job.work / "crate.spp"), unsaved=True)
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertEqual((loop.quit, painter.open, painter.calls), (0, True, []))
        self.assertIsNone(job.said())

    def test_a_window_that_cannot_make_a_new_project_puts_the_earlier_one_back(self):
        for step in ("create", "save_as"):
            with self.subTest(step=step):
                job = Job(self, self.PLUGIN, "edit_in_painter", "open", {}, model())
                project = job.work / "crate.spp"
                project.write_text("the person's paint")
                loop = Loop()
                painter = Painter(loop)

                def full(*_given, **_named):
                    raise RuntimeError("no space left")
                setattr(painter.modules["substance_painter"].project, step, full)
                run_script(self, PAINTER / "painter" / "edit.py", job, painter.modules, loop)
                self.assertIn("could not open this model", loop.boxes[-1])
                self.assertEqual(project.read_text(), "the person's paint")
                self.assertEqual(list(job.work.glob("*-previous-*")), [])
                self.assertFalse((job.work / "crate.open.json").exists())

    def test_a_job_script_run_by_hand_never_closes_the_person_s_painter(self):
        job = Job(self, self.PLUGIN, "texture_model", "job", {}, model())
        shutil.rmtree(job.folder)
        loop = Loop()
        painter = Painter(loop)
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertEqual(loop.quit, 0)

    def test_a_job_that_cannot_save_puts_the_earlier_project_back(self):
        job = Job(self, self.PLUGIN, "texture_model", "job", {"bake": False}, model())
        project = job.work / "crate.spp"
        project.write_text("the person's paint")
        loop = Loop()
        painter = Painter(loop)

        def full(_path, _mode):
            raise RuntimeError("no space left")
        painter.modules["substance_painter"].project.save_as = full
        run_script(self, PAINTER / "painter" / "texture.py", job, painter.modules, loop)
        self.assertIn("problem", job.said())
        self.assertEqual(project.read_text(), "the person's paint")
        self.assertEqual(list(job.work.glob("*-previous-*")), [])

    def test_a_job_for_another_plugin_or_tool_is_refused(self):
        job = Job(self, "cashel.other", "texture_model", "job", {}, model())
        job, painter, loop = self.run_tool("texture_model", "job", {}, job=job)
        self.assertIn("incomplete", job.said()["problem"])
        self.assertEqual(painter.calls, [])
        self.assertEqual(loop.quit, 1)

    def test_scripts_leave_the_plugin_folder_unchanged(self):
        before = sorted(p.relative_to(PAINTER).as_posix() for p in PAINTER.rglob("*"))
        self.run_tool("texture_model", "job", {"bake": False})
        self.assertEqual(before, sorted(p.relative_to(PAINTER).as_posix() for p in PAINTER.rglob("*")))


class DesignerTools(unittest.TestCase):
    PLUGIN = "cashel.substance-designer-bridge"
    SCRIPTS = {"edit_in_designer": "edit.py", "render_material": "render.py",
               "list_material_inputs": "inputs.py"}

    def run_tool(self, tool, arguments, job=None, callback=True, before=None, version="12.1.0"):
        way = "open" if tool == "edit_in_designer" else "job"
        job = job or Job(self, self.PLUGIN, tool, way, arguments, model(("Wood", "Metal")))
        if job is not None:
            job.write(self.PLUGIN, tool, way, arguments)
        loop = Loop()
        standin = Designer(loop, callback=callback, version=version)
        if before:
            before(standin, job)
        run_script(self, DESIGNER / "designer" / self.SCRIPTS[tool], job, standin.modules, loop,
                   most=500 if callback else 3, strict=callback)
        return job, standin, loop

    def made(self, standin, job, inputs=()):
        """A package with a graph whose roughness is an input."""
        package = standin.Package()
        graph = standin.Graph(package)
        graph.identifier = "bark"
        for usage, colour in (("basecolor", (0.4, 0.2, 0.1)), ("roughness", (0.5, 0.5, 0.5)),
                              ("ambientocclusion", (0.9, 0.9, 0.9))):
            uniform = graph.newNode("sbs::compositing::uniform")
            uniform.colour = colour
            out = graph.newNode("sbs::compositing::output")
            out.annotations["identifier"] = Value("string", usage)
            out.source = uniform
        for identifier, kind in inputs:
            graph.inputs[identifier] = standin.Prop(identifier, kind, identifier.title())
        standin.save(package, str(job.work / "crate.sbs"))
        standin.callbacks.clear()

    def test_a_first_render_makes_a_plain_material(self):
        job, designer, loop = self.run_tool("render_material", {"size": 512})
        self.assertIn("Rendered Crate at 512 pixels with 0 inputs changed, on 2 parts", job.said()["says"])
        self.assertIn("plain one", job.said()["says"])
        document, binary = parse(job.back())
        for material in document["materials"]:
            pbr = material["pbrMetallicRoughness"]
            self.assertIn("metallicRoughnessTexture", pbr)
            self.assertIn("normalTexture", material)
        base = image_bytes(document, binary, document["materials"][0]["pbrMetallicRoughness"]
                           ["baseColorTexture"]["index"])
        (pngs,) = load(DESIGNER / "designer", "cashel_png")
        self.assertEqual(pngs.read(base).pixels[:3], bytes([153, 153, 153]))
        normal = image_bytes(document, binary, document["materials"][0]["normalTexture"]["index"])
        self.assertEqual(pngs.read(normal).pixels[:3], bytes([128, 127, 255]))  # DirectX turned.
        self.assertTrue((job.work / "crate.sbs").is_file())
        self.assertIn(("compute", "material", (9, 9)), designer.calls)
        self.assertEqual(loop.quit, 1)

    def test_sliders_are_set_by_name_and_kept(self):
        job = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        arguments = {"inputs": {"roughness": 0.8, "tint": "#FF0000", "scale": [2, 3]}}
        _, designer, _ = self.run_tool(
            "render_material", arguments, job=job,
            before=lambda d, j: self.made(d, j, (("roughness", "float"), ("tint", "ColorRGBA"),
                                                 ("scale", "float2"))))
        self.assertIn("3 inputs changed", job.said()["says"])
        document, binary = parse(job.back())
        material = document["materials"][0]
        self.assertEqual(material["occlusionTexture"], material["pbrMetallicRoughness"]["metallicRoughnessTexture"])
        (pngs,) = load(DESIGNER / "designer", "cashel_png")
        packed = pngs.read(image_bytes(document, binary, material["occlusionTexture"]["index"]))
        self.assertEqual(packed.pixels[:3], bytes([230, 204, 0]))
        kept = json.loads((job.work / "crate.sbs").read_text())["graphs"][0]["values"]
        self.assertEqual(kept["roughness"], ["float", 0.8])
        self.assertEqual(kept["tint"][0], "ColorRGBA")

    def test_the_material_from_before_is_kept(self):
        job = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        before = {}

        def made(designer, made_job):
            self.made(designer, made_job, (("roughness", "float"),))
            before["text"] = (made_job.work / "crate.sbs").read_text()
        self.run_tool("render_material", {"inputs": {"roughness": 0.8}}, job=job, before=made)
        self.assertIn("kept beside it, with -previous- in its name", job.said()["says"])
        previous = job.work / f"crate-previous-{JOB_ID}.sbs"
        self.assertEqual(previous.read_text(), before["text"])
        self.assertNotEqual((job.work / "crate.sbs").read_text(), before["text"])
        # A material this job made has nothing before it to keep.
        plain = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        self.run_tool("render_material", {}, job=plain)
        self.assertEqual([p.name for p in plain.work.glob("*-previous-*")], [])

    def test_an_older_designer_is_told_it_is_too_old_and_closes(self):
        for version in ("11.3.0", "2021.1.2", "Designer 10"):
            job, designer, loop = self.run_tool("render_material", {}, version=version)
            self.assertIn("needs Designer 12 or newer", job.said()["problem"])
            self.assertIsNone(job.back())
            self.assertEqual(loop.quit, 1)
        _, _, loop = self.run_tool("edit_in_designer", {}, version="11.0")
        self.assertIn("needs Designer 12 or newer", loop.boxes[-1])
        for version in ("12.0.0", "2022.1", "15.0.3", "", None):
            job, _, _ = self.run_tool("render_material", {}, version=version)
            self.assertIn("Rendered", job.said()["says"])

    def test_a_save_as_leaves_the_original_linked(self):
        job, designer, loop = self.run_tool("edit_in_designer", {})
        manager = designer.app.getPackageMgr()
        original = job.work / "crate.sbs"
        # Save As moved the open package to a copy, then the original was opened again.
        designer.opened[0].path = str(job.work / "copy.sbs")
        opened = manager.loadUserPackage(str(original))
        opened.graphs[0].getOutputNodes()[0].source.colour = (1.0, 0.0, 0.0)
        manager.savePackage(opened)
        loop.run()
        document, binary = parse(job.back())
        base = image_bytes(document, binary, document["materials"][0]["pbrMetallicRoughness"]
                           ["baseColorTexture"]["index"])
        (pngs,) = load(DESIGNER / "designer", "cashel_png")
        self.assertEqual(pngs.read(base).pixels[:3], bytes([255, 0, 0]))

    def test_unknown_or_wrong_sliders_change_nothing(self):
        job = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        self.run_tool("render_material", {"inputs": {"shine": 1}}, job=job,
                      before=lambda d, j: self.made(d, j, (("roughness", "float"),)))
        self.assertIn("no input called shine. It has: roughness", job.said()["problem"])
        self.assertIsNone(job.back())
        self.run_tool("render_material", {"inputs": {"roughness": "high"}}, job=job)
        self.assertIn("Give roughness as a number", job.said()["problem"])
        self.run_tool("render_material", {"inputs": {"roughness": 1}, "extra": 1}, job=job)
        self.assertIn("Give only", job.said()["problem"])
        plain = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        self.run_tool("render_material", {"inputs": {"roughness": 1}}, job=plain)
        self.assertIn("no inputs to set", plain.said()["problem"])

    def test_listing_says_the_sliders_and_changes_nothing(self):
        job = Job(self, self.PLUGIN, "list_material_inputs", "job", {}, model())
        _, designer, loop = self.run_tool(
            "list_material_inputs", {}, job=job, before=lambda d, j: self.made(d, j, (("roughness", "float"),)))
        says = job.said()["says"]
        self.assertIn("material bark", says)
        self.assertIn('"input": "roughness"', says)
        self.assertIn("maps: ao, base, roughness", says)
        self.assertIsNone(job.back())
        self.assertNotIn("compute", [c[0] for c in designer.calls])
        self.assertEqual(loop.quit, 1)

    def test_a_long_list_of_sliders_is_cut_to_whole_entries(self):
        job = Job(self, self.PLUGIN, "list_material_inputs", "job", {}, model())
        many = tuple((f"slider_number_{n:03}", "float") for n in range(120))
        self.run_tool("list_material_inputs", {}, job=job, before=lambda d, j: self.made(d, j, many))
        says = job.said()["says"]
        self.assertLessEqual(len(says), 1900)
        listed = says.split("Inputs: ", 1)[1]
        self.assertRegex(listed, r"\] and \d+ more \(name one with material")
        json.loads(listed[:listed.rindex("]") + 1])  # Whole entries only.

    def test_a_material_open_in_a_window_is_never_changed_or_opened_twice(self):
        job, designer, loop = self.run_tool("edit_in_designer", {})
        note, package = job.work / "crate.open.json", job.work / "crate.sbs"
        self.assertEqual(json.loads(note.read_text())["job"], JOB_ID)
        designer.opened[0].path = str(job.work / "copy.sbs")
        loop.beat()
        self.assertFalse(note.exists())
        designer.opened[0].path = str(package)
        loop.beat()
        self.assertTrue(note.exists())
        loop.leave()
        self.assertFalse(note.exists())

        before = package.read_bytes()
        for tool in ("render_material", "edit_in_designer"):
            for age, runs in ((0, False), (60, False), (180, True)):
                with self.subTest(tool=tool, age=age):
                    note.write_text(json.dumps({"job": "f" * 24, "at": time.time() - age}))
                    (job.folder / "said.json").unlink(missing_ok=True)
                    _, designer, loop = self.run_tool(tool, {}, job=job)
                    self.assertEqual(bool(designer.opened), runs)
                    if not runs:
                        said = job.said()["problem"] if tool == "render_material" else loop.boxes[-1]
                        self.assertIn("still open in another Designer window", said)
                        self.assertEqual(package.read_bytes(), before)
                    before = package.read_bytes()
        # Reading the sliders changes nothing, so it may run beside the window.
        note.write_text(json.dumps({"job": "f" * 24, "at": time.time()}))
        self.run_tool("list_material_inputs", {}, job=job)
        self.assertIn("material", job.said()["says"])

    def test_a_material_saved_while_its_sliders_are_changed_is_never_written_over(self):
        job = Job(self, self.PLUGIN, "render_material", "job", {}, model())
        note, package = job.work / "crate.open.json", job.work / "crate.sbs"

        def meanwhile(act):
            """Has the person do something while Designer makes the maps."""
            def before(designer, made_job):
                if not package.exists():
                    self.made(designer, made_job, (("roughness", "float"),))
                compute = designer.Graph.compute

                def slow(graph):
                    self.assertEqual(json.loads(note.read_text())["job"], JOB_ID)
                    act()
                    return compute(graph)
                designer.Graph.compute = slow
            return before

        def opened():
            package.write_text("the person's save")
            note.write_text(json.dumps({"job": "f" * 24, "at": time.time()}))

        def saved_and_closed():
            package.write_text("the person's save")
        for act, words in ((opened, "still open in another Designer window"),
                           (saved_and_closed, "was saved in Designer while")):
            with self.subTest(words=words):
                for left in (package, note, job.folder / "said.json"):
                    left.unlink(missing_ok=True)
                self.run_tool("render_material", {"inputs": {"roughness": 0.8}}, job=job, before=meanwhile(act))
                self.assertIn(words, job.said()["problem"])
                self.assertIsNone(job.back())
                self.assertEqual(package.read_text(), "the person's save")
                self.assertEqual(list(job.work.glob("*-previous-*")), [])
                # Another window's note is never taken away.
                self.assertEqual(note.exists(), act is opened)
        # Its own note is gone once it is done.
        for left in (package, note, job.folder / "said.json"):
            left.unlink(missing_ok=True)
        self.run_tool("render_material", {"inputs": {"roughness": 0.8}}, job=job, before=meanwhile(lambda: None))
        self.assertIn("Rendered", job.said()["says"])
        self.assertFalse(note.exists())

    def test_a_slider_script_run_by_hand_never_closes_the_person_s_designer(self):
        for script in ("render_material", "list_material_inputs"):
            job = Job(self, self.PLUGIN, script, "job", {}, model())
            shutil.rmtree(job.folder)
            loop = Loop()
            designer = Designer(loop)
            run_script(self, DESIGNER / "designer" / self.SCRIPTS[script], job, designer.modules, loop)
            self.assertEqual(loop.quit, 0)

    def test_a_job_script_run_in_the_editing_window_changes_nothing(self):
        for script in ("render.py", "inputs.py"):
            with self.subTest(script=script):
                job = Job(self, self.PLUGIN, "edit_in_designer", "open", {}, model())
                loop = Loop()
                standin = Designer(loop)
                run_script(self, DESIGNER / "designer" / script, job, standin.modules, loop)
                self.assertEqual(loop.quit, 0)
                self.assertIsNone(job.said())
                self.assertEqual(list(job.work.iterdir()), [])

    def test_a_first_render_that_fails_leaves_no_plain_material(self):
        for arguments, data, words in (({"inputs": {"roughness": 1}}, model(), "no inputs to set"),
                                       ({}, model(uv=False), "UV")):
            with self.subTest(words=words):
                job = Job(self, self.PLUGIN, "render_material", "job", arguments, data)
                job, _, loop = self.run_tool("render_material", arguments, job=job)
                self.assertIn(words, job.said()["problem"])
                self.assertEqual(list(job.work.iterdir()), [])
                self.assertEqual(loop.quit, 1)

    def test_a_save_made_while_the_last_one_is_sent_is_sent_next(self):
        job, designer, loop = self.run_tool("edit_in_designer", {})
        session = loop.leaving[0].__self__
        sent, bring_back = [], sys.modules["cashel_designer"].bring_back

        def slow(*given):
            sent.append(1)
            if len(sent) == 1:
                session.send()
            return bring_back(*given)
        with mock.patch.object(sys.modules["cashel_designer"], "bring_back", slow):
            session.send()
            loop.run()
        self.assertEqual(len(sent), 2)

    def test_editing_sends_each_save_of_the_linked_package(self):
        for callback in (True, False):
            job, designer, loop = self.run_tool("edit_in_designer", {}, callback=callback)
            self.assertIn(("editor", "material"), designer.calls)
            self.assertIsNone(job.back())
            self.assertEqual(loop.quit, 0)
            if callback:
                # A failed save, or a save of another package, sends nothing and says nothing.
                told = len(loop.boxes)
                designer.callbacks[0](str(job.work / "crate.sbs"), False)
                designer.callbacks[0](str(job.work / "copy.sbs"), True)
                loop.run(strict=False)
                self.assertIsNone(job.back())
                self.assertEqual(len(loop.boxes), told)
                designer.callbacks[0](str(job.work / "crate.sbs"), True)
                loop.run()
                self.assertIsNotNone(job.back())
                self.assertIn("Handed Crate", loop.boxes[-1])
            else:
                # Without a save callback the script looks at the file's stamp.
                with open(job.work / "crate.sbs", "a") as package:
                    package.write(" ")
                loop.run(3, strict=False)
                self.assertIsNotNone(job.back())


if __name__ == "__main__":
    unittest.main()
