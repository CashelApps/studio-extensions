# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Read Studio's hand-off, and open, read and write its pictures in Krita.

Every script here runs in Krita's own script runner, with no window, and
touches only the job's folder and the game's work folder. Nothing changes
in the game unless a whole picture is in the job's `back` folder and the
script says what it did.
"""

import hashlib
import json
import os
import re
import tempfile

from krita import InfoObject, Krita

PLUGIN = "cashel.krita-bridge"
INVALID = "The picture hand-off is incomplete. Start the tool again from Studio."
FAILED = "Krita could not do this. Check that the file opens in Krita, then try again."
# The colour Studio's pictures are in.
MODEL = "RGBA"
PROFILE = "sRGB-elle-V2-srgbtrc.icc"
# Bytes of one pixel, blue, green, red then how solid it is, by depth.
PIXEL = {"U8": 4, "U16": 8}
# More than this is not one game's picture, and would not fit in memory
# beside the copies a job makes of it.
MOST_PIXELS = 8192 * 8192


class Problem(Exception):
    """Only these plain, path-free words are shown in Studio."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)
    return condition


def plain(value):
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", value)


def inside(root, *parts):
    """A path below `root`, refused when a link leads it anywhere else."""
    path = os.path.join(root, *parts)
    require(os.path.normcase(os.path.realpath(path)) == os.path.normcase(path))
    return path


def read_json(path, limit):
    with open(path, "rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit)
    value = json.loads(data)
    require(isinstance(value, dict))
    return value


def write_json(path, value):
    file = tempfile.NamedTemporaryFile(
        "w", dir=os.path.dirname(path), delete=False, encoding="utf-8")
    try:
        with file:
            json.dump(value, file)
        os.replace(file.name, path)
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


class Job:
    """One job of `tool`, checked: its arguments and its pictures."""

    def __init__(self, tool):
        given = os.environ.get("CASHEL_BRIDGE_JOB") or ""
        require(os.path.isabs(given) and os.path.isdir(given))
        self.folder = os.path.realpath(given)
        told = read_json(inside(self.folder, "job.json"), 2 * 1024 * 1024)
        require(told.get("layout") == 1 and told.get("plugin") == PLUGIN)
        require(told.get("tool") == tool and told.get("way") == "job")
        require(told.get("job") == os.path.basename(self.folder))
        require(plain(told.get("game")) and isinstance(told.get("arguments"), dict))
        self.arguments = told["arguments"]
        require(isinstance(told.get("work"), str) and os.path.isdir(told["work"]))
        self.work = os.path.realpath(told["work"])
        require(os.path.basename(self.work) == told["game"])
        require(os.path.basename(os.path.dirname(self.work)) == PLUGIN)
        require(os.path.isdir(inside(self.folder, "back")))
        self.pictures = told.get("objects")
        require(isinstance(self.pictures, list) and self.pictures, "Choose a picture first.")
        for picture in self.pictures:
            require(isinstance(picture, dict) and picture.get("kind") == "image")
            asset = picture.get("asset")
            require(plain(asset) and isinstance(picture.get("name"), str))
            require(picture.get("file") == "out/%s.png" % asset)
            require(picture.get("back") == "back/%s.png" % asset)
            picture["path"] = inside(self.folder, "out", asset + ".png")

    def named(self, asset):
        """The picture `asset`, or the job's one picture when None."""
        if asset is None:
            require(len(self.pictures) == 1, "Name the picture to work on as asset.")
            return self.pictures[0]
        return next((one for one in self.pictures if one["asset"] == asset), None)

    def back(self, picture):
        return inside(self.folder, "back", picture["asset"] + ".png")

    def scratch(self, name):
        return inside(self.folder, name)

    def kept(self, picture, ending):
        """A file of this plugin's own, kept for the game between jobs. Most
        disks on Windows and a Mac take `Rock` and `rock` for one name."""
        asset = picture["asset"]
        if asset != asset.lower():
            asset += "-" + hashlib.sha256(asset.encode()).hexdigest()[:8]
        return inside(self.work, asset + ending)

    def number(self, key, usual, least, most, whole=False, among=None):
        among = self.arguments if among is None else among
        value = among.get(key)
        if value is None:
            return usual
        kind = "a whole number" if whole else "a number"
        ok = isinstance(value, (int, float)) and not isinstance(value, bool)
        ok = ok and least <= value <= most and (not whole or value == int(value))
        require(ok, "Choose %s from %g to %g for %s." % (kind, least, most, key))
        return int(value) if whole else float(value)


def label(picture):
    return picture["name"] or picture["asset"]


class Pixels:
    """A picture's pixels, `size` bytes each, row by row from the top."""

    def __init__(self, data, width, height, size):
        require(len(data) == width * height * size,
                "Krita could not read the whole picture. Nothing was changed.")
        self.data, self.width, self.height, self.size = data, width, height, size

    def rows(self):
        step = self.width * self.size
        return (self.data[at:at + step] for at in range(0, len(self.data), step))

    def solid(self):
        """Whether no part of it can be seen through."""
        alpha = self.data[self.size - 1::self.size]
        if alpha.count(255) != len(alpha):
            return False
        if self.size == 4:
            return True
        low = self.data[self.size - 2::self.size]
        return low.count(255) == len(low)

    def rolled(self, right, down):
        """Moved `right` and `down`, what leaves one side coming in on the
        other."""
        cut = (self.width - right) % self.width * self.size
        rows = [row[cut:] + row[:cut] for row in self.rows()]
        cut = (self.height - down) % self.height
        return Pixels(b"".join(rows[cut:] + rows[:cut]), self.width, self.height, self.size)

    def part(self, x, y, width, height):
        rows = []
        for at in range(y, y + height):
            start = (at * self.width + x) * self.size
            rows.append(self.data[start:start + width * self.size])
        return Pixels(b"".join(rows), width, height, self.size)

    def repeated(self, across, down):
        """With `across` more pixels on its left and right and `down` more
        above and under it, as if it repeated."""
        times = across // self.width + 1
        cut = (times * self.width - across) * self.size
        long = (self.width + 2 * across) * self.size
        rows = [(row * (2 * times + 1))[cut:cut + long] for row in self.rows()]
        rows = [rows[at % self.height] for at in range(-down, self.height + down)]
        return Pixels(b"".join(rows), self.width + 2 * across, self.height + 2 * down, self.size)


def krita():
    app = Krita.instance()
    app.setBatchmode(True)
    return app


def finished(document):
    document.refreshProjection()
    document.waitForDone()


def opened(path, name):
    """The document of the picture at `path`, in Studio's colours, or a
    plain refusal that names it as `name`."""
    document = krita().openDocument(path)
    require(document is not None, "Krita could not open %s." % name)
    document.setBatchmode(True)
    require(document.width() * document.height() <= MOST_PIXELS,
            "%s is %d x %d pixels, too large for these jobs. Use one of at most 8192 x 8192."
            % (name, document.width(), document.height()))
    depth = document.colorDepth()
    if document.colorModel() != MODEL or depth not in PIXEL:
        depth = depth if depth in PIXEL else "U16"
        require(document.setColorSpace(MODEL, depth, PROFILE),
                "Krita could not read the colours of %s." % name)
        finished(document)
    return document


def pixels(document):
    """What the whole document looks like."""
    width, height = document.width(), document.height()
    data = bytes(document.pixelData(0, 0, width, height))
    return Pixels(data, width, height, PIXEL[document.colorDepth()])


def blank(name, like, width, height):
    """An empty document in the colours of `like`, and its one layer."""
    document = krita().createDocument(
        width, height, name, MODEL, like.colorDepth(), like.colorProfile(), 72.0)
    require(document is not None, "Krita could not make a new picture.")
    document.setBatchmode(True)
    for node in document.topLevelNodes():
        node.remove()
    return document, paint(document, name)


def paint(document, name, above=None):
    """A new empty layer on top, or straight above the layer `above`."""
    layer = document.createNode(name, "paintlayer")
    document.rootNode().addChildNode(layer, above)
    return layer


def fill(layer, picture, x=0, y=0):
    layer.setPixelData(picture.data, x, y, picture.width, picture.height)


def saved(document, job, picture):
    """Writes what the document looks like as the picture that comes back,
    whole or not at all."""
    finished(document)
    options = InfoObject()
    for key, value in (
        ("alpha", not pixels(document).solid()), ("compression", 6), ("forceSRGB", False), ("indexed", False),
        ("interlaced", False), ("saveSRGBProfile", False), ("storeMetaData", False),
        ("storeAuthor", False), ("downsample", False), ("saveAsHDR", False),
    ):
        options.setProperty(key, value)
    path = job.scratch("saving-%s.png" % picture["asset"])
    require(document.exportImage(path, options) and os.path.isfile(path),
            "Krita could not save %s. Nothing was changed." % label(picture))
    return path


def publish(path, job, picture):
    os.replace(path, job.back(picture))


def digest(picture):
    """What tells one picture from another: its size and every pixel, so
    the same picture written another way is still the same."""
    found = hashlib.sha256(b"%d %d %d " % (picture.width, picture.height, picture.size))
    found.update(picture.data)
    return found.hexdigest()


def run(tool, work):
    """Runs `work` on the job, and says what came of it."""
    folder = os.environ.get("CASHEL_BRIDGE_JOB") or ""
    if not os.path.isabs(folder):
        raise SystemExit(INVALID)
    try:
        said = {"says": work(Job(tool))}
    except Problem as problem:
        said = {"problem": str(problem)}
    except Exception:
        # Whatever else went wrong may name folders on this computer.
        said = {"problem": FAILED}
    write_json(os.path.join(folder, "said.json"), said)
