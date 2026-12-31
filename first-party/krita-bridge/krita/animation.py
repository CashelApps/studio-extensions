# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Lay the frames of an animation drawn in Krita out as a sprite sheet."""

import io
import json
import locale
import math
import os
import re
import shutil
import sys
import xml.etree.ElementTree as tree
import zipfile
import zlib
from urllib.parse import unquote
from xml.parsers import expat
from xml.sax.saxutils import XMLGenerator

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cashel_job as kit  # noqa: E402

# The most frames the game reads from one sheet.
MOST_FRAMES = 1024
# The largest list of layers that is read from a Krita file, in bytes.
MOST_LISTED = 32 * 1024 * 1024
# The most a Krita file holds when unpacked, in bytes.
MOST_HELD = 2 * 1000 * 1000 * 1000
# How much of a part is unpacked at a time, in bytes.
PIECE = 1024 * 1024
# The kinds of layer and mask a sheet can show. Krita draws no shapes or
# text without its window, so a vector layer isn't one.
DRAWN = {"paintlayer", "grouplayer", "adjustmentlayer", "generatorlayer", "clonelayer", "transparencymask",
         "filtermask", "transformmask", "selectionmask", "colorizemask"}
UNREADABLE = "That is not a Krita file this can read. Save it again in Krita."
VECTOR = ("That Krita file has a vector layer or a vector selection, which this can't draw. In a copy, turn a vector "
          "layer into a paint layer (Layer > Convert) or take the selection out, save, and give that file.")


def chosen_file(words, own):
    """A copy at `own` of the person's Krita file, which this only reads."""
    kit.require(isinstance(words, str) and os.path.isabs(words)
                and words.lower().endswith(".kra"),
                "Give file as the full path of the Krita file with the animation, ending in .kra.")
    # Looking at another computer's file on Windows signs in to it first,
    # and only a path that starts with a drive is sure not to be one.
    kit.require(not away(words) and (os.name != "nt" or re.match(r"[A-Za-z]:[\\/]", words)),
                "Give a Krita file that is on this computer, not on another one.")
    kit.require(os.path.isfile(words), "There is no Krita file at that path.")
    copied(words, own)
    all_its_own(own)
    return own


def named(part):
    """What Krita calls a part of its file. It writes the names as UTF-8 or
    in the computer's own letters, and doesn't say so in the file. Any second
    name a part has is passed over, as Krita does."""
    words = part.orig_filename
    if not part.flag_bits & 0x800:
        for letters in ("utf-8", locale.getpreferredencoding(False)):
            try:
                return words.encode("cp437").decode(letters)
            except UnicodeError:
                pass
    return words


def copied(path, own):
    """Writes each part this finds in a Krita file to a new one at `own`, and
    its lists again. A file can be made so that Krita finds other parts in
    it, or reads other words in a list, than Python does. The new one has
    only what this read, so what is checked is what Krita opens."""
    try:
        with zipfile.ZipFile(path) as given, \
                zipfile.ZipFile(own, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as new:
            parts = [(zipfile.ZipInfo(named(part)).filename, part) for part in given.infolist()]
            # Krita only stores or deflates a part. Python unpacks the other
            # ways without a limit, whatever size a part says it has.
            if any(part.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED) for _, part in parts):
                raise KeyError(path)
            # Of two parts with one name, Krita could open either.
            if len({name.replace("\\", "/").casefold() for name, _ in parts}) != len(parts):
                raise KeyError(path)
            kit.require(sum(part.file_size for _, part in parts) <= MOST_HELD,
                        "That Krita file is too large for these jobs. In a copy, take out the layers the "
                        "animation doesn't need, save, and give that file.")
            kit.require(sum(part.file_size for name, part in parts if is_list(name)) <= MOST_LISTED,
                        "That Krita file lists more layers than this can read.")
            for name, part in parts:
                # A part can hold far more than the size it says. Reading it a
                # piece at a time stops at that size, and all at once doesn't.
                with given.open(part) as one:
                    if is_list(name):
                        whole = io.BytesIO()
                        shutil.copyfileobj(one, whole, PIECE)
                        new.writestr(name, again(whole.getvalue()))
                    else:
                        with new.open(name, "w") as other:
                            shutil.copyfileobj(one, other, PIECE)
    except OSError:
        kit.require(False, "That Krita file could not be copied for this job. Check that it opens in Krita "
                    "and that this computer has room for a copy, then try again.")
    except (LookupError, EOFError, RuntimeError, ValueError, zipfile.BadZipFile, zlib.error):
        kit.require(False, UNREADABLE)


def is_list(name):
    """Whether a part of a Krita file is written in XML: its layers, frames,
    sounds, vector drawings and the settings of its filter, fill and
    transform layers."""
    return name.casefold().endswith((".xml", ".svg", ".filterconfig", ".transformconfig"))


def again(data):
    """A list written again with the same elements, settings and words, all
    as plain UTF-8 letters, but without the reference pictures, which are no
    part of the drawing and can be other files. Refuses one with words of its
    own to spell out, or settings of its own to give every element: a few
    lines of those can fill the computer's memory. Krita writes neither."""
    left_out = 0

    def spells(*_):
        raise ValueError("an entity or a default setting")

    def starts(name, settings):
        nonlocal left_out
        if left_out or "referenceimages" in kinds(settings):
            left_out += 1
        else:
            writer.startElement(name, settings)

    def ends(name):
        nonlocal left_out
        if left_out:
            left_out -= 1
        else:
            writer.endElement(name)

    def says(words):
        if not left_out:
            writer.characters(words)
    # A layer whose filter has no settings can have an empty part.
    if not data.strip():
        return b""
    new = io.StringIO()
    writer, reader = XMLGenerator(new, "utf-8", True), expat.ParserCreate()
    reader.EntityDeclHandler = reader.AttlistDeclHandler = spells
    # Krita looks for the kind of list here.
    reader.StartDoctypeDeclHandler = lambda name, *_: new.write("<!DOCTYPE %s>\n" % name)
    reader.StartElementHandler = starts
    reader.EndElementHandler = ends
    reader.CharacterDataHandler = says
    writer.startDocument()
    try:
        reader.Parse(data, True)
    except expat.ExpatError as error:
        raise ValueError(str(error)) from None
    writer.endDocument()
    return new.getvalue().encode("utf-8")


def kinds(settings):
    """What kind of layer an element is, as newer and older Kritas say it."""
    return {settings[key] for key in ("nodetype", "layertype") if key in settings}


def listed(path):
    """What a Krita file lists, by the name of each part."""
    with zipfile.ZipFile(path) as file:
        parts = {name: file.read(name) for name in file.namelist() if is_list(name)}
    return {name: tree.fromstring(data) for name, data in parts.items()
            if data or name.casefold().endswith((".xml", ".svg"))}


def away(words):
    """Whether Windows could take this path for one on another computer."""
    return words.replace("\\", "/").startswith(("//", "/??/"))


def elsewhere(words):
    """Whether Krita would look for a file named like this on another
    computer, which on Windows signs in to it."""
    words = unquote(words).strip().replace("\\", "/").casefold()
    return away(words) or (
        words.startswith("file:") and not re.match("file:(//)?/(?!/)", words))


def all_its_own(path):
    """Refuses a Krita file that Krita would fill from another file as it
    opens it, since that file could be anywhere, and one too large to open."""
    try:
        parts = listed(path)
        image = [one for one in parts["maindoc.xml"].iter() if one.tag.rpartition("}")[2] == "IMAGE"]
        sizes = [int(one.attrib["width"]) * int(one.attrib["height"]) for one in image]
        if not sizes:
            raise ValueError(path)
    except (LookupError, EOFError, OSError, RuntimeError, ValueError, tree.ParseError, zipfile.BadZipFile, zlib.error):
        kit.require(False, UNREADABLE)
    kit.require(max(sizes) <= kit.MOST_PIXELS, "That Krita file is too large for these jobs. "
                "Use one of at most 8192 x 8192 pixels.")
    kit.require(not any(re.search(r"\.shape(layer|selection)[/\\]|content\.svg$", name.casefold()) for name in parts),
                VECTOR)
    for name, part in parts.items():
        settings = name.casefold().endswith((".filterconfig", ".transformconfig"))
        for one in part.iter():
            # A filter keeps each setting as an element's own words. Krita
            # joins the pieces when something stands between them.
            kept = "".join(one.itertext()).strip() if settings else ""
            kit.require(not kept or one.get("name") != "filename" and not elsewhere(kept),
                        "That Krita file has a filter or fill layer that uses another file. In a copy, flatten or "
                        "remove that layer, save, and give that file.")
            kind = {one.casefold() for one in kinds(one.attrib)}
            kit.require("filelayer" not in kind, "That Krita file has a file layer, which shows another file. In a "
                        "copy, turn it into a paint layer (Layer > Convert), save, and give that file.")
            kit.require("shapelayer" not in kind, VECTOR)
            kit.require(kind <= DRAWN, "That Krita file has a kind of layer this can't draw. In a copy, flatten or "
                        "remove that layer, save, and give that file.")
            for what, words in one.attrib.items():
                kit.require(what == "name" or not elsewhere(words), "That Krita file uses a file on another "
                            "computer. In a copy, take it out, save, and give that file.")


def drawings(document, first, last, most):
    """Each different drawing from frame `first` to `last`, at most
    `most`, and how many frames it stays: one held for three frames is one
    drawing."""
    found = []
    for at in range(first, last + 1):
        document.setCurrentTime(at)
        kit.finished(document)
        shown = kit.pixels(document)
        if found and found[-1][0].data == shown.data:
            found[-1][1] += 1
        else:
            kit.require(len(found) < most, "A sheet holds at most %d drawings of this size. "
                        "Choose fewer frames with first and last, or a smaller scale." % most)
            found.append([shown, 1])
    return found


def laid_out(count, width, height, most, asked):
    """How many columns fit `count` frames in a sheet no wider or higher
    than `most`, close to square unless `asked`."""
    columns = min(asked, count) if asked else min(
        count, most // width, math.ceil(math.sqrt(count * height / width)))
    # A nearly square sheet can be a row too high for the last few.
    while not asked and -(-count // columns) * height > most:
        columns += 1
    rows = -(-count // columns)
    kit.require(columns * width <= most and rows * height <= most,
                "%d drawings of %d x %d pixels don't fit a sheet of at most %d pixels on a side. "
                "Choose fewer frames or a smaller scale." % (count, width, height, most))
    return columns, rows


def animation_to_sheet(job):
    picture = job.named(job.arguments.get("asset"))
    kit.require(picture is not None, "Name the picture to fill as asset.")
    document = kit.opened(chosen_file(job.arguments.get("file"), job.scratch("chosen.kra")), "that file")
    kit.require(document.animationLength() > 0 and any(
        node.animated() for node in every(document.rootNode())),
        "That Krita file has no animation in it. Draw its frames on Krita's timeline first.")
    speed = document.framesPerSecond()
    starts, ends = document.fullClipRangeStartTime(), document.fullClipRangeEndTime()
    first = job.number("first", starts, 0, 100000, True)
    last = job.number("last", ends, 0, 100000, True)
    kit.require(first <= last, "Choose a last frame that isn't before the first.")
    kit.require(last - first < 10000, "That is more than 10,000 frames. Choose first and last.")
    scale = job.number("scale", 1, 0.05, 1)
    if scale < 1:
        kit.require(min(document.width(), document.height()) * scale >= 1, "That scale is too small.")
        document.scaleImage(max(1, round(document.width() * scale)),
                            max(1, round(document.height() * scale)),
                            int(document.xRes()), int(document.yRes()), "Bicubic")
        kit.finished(document)
    width, height = document.width(), document.height()
    most = min(int(picture.get("most_side") or 4096), 8192)
    fit = (most // width) * (most // height)
    kit.require(fit > 0, "Its frames are %d x %d pixels, larger than a sheet's %d pixels on a side. "
                "Choose a smaller scale." % (width, height, most))
    found = drawings(document, first, last, min(MOST_FRAMES, fit))
    kit.require(any(shown.data.count(0) != len(shown.data) for shown, _ in found),
                "Those frames are all empty.")
    columns, rows = laid_out(len(found), width, height, most,
                             job.number("columns", None, 1, 1024, True))
    sheet, layer = kit.blank("Sheet", document, columns * width, rows * height)
    frames, shown_for = [], 0
    for at, (shown, held) in enumerate(found):
        x, y = at % columns * width, at // columns * height
        kit.fill(layer, shown, x, y)
        # Rounded from the start each time, so a long animation keeps time.
        until = shown_for + held
        time = round(1000 * until / speed) - round(1000 * shown_for / speed)
        shown_for = until
        frames.append({
            "filename": "%s %d" % (picture["asset"], at),
            "frame": {"x": x, "y": y, "w": width, "h": height},
            "rotated": False, "trimmed": False,
            "spriteSourceSize": {"x": 0, "y": 0, "w": width, "h": height},
            "sourceSize": {"w": width, "h": height},
            "duration": max(1, min(65535, time)),
        })
    path = kit.saved(sheet, job, picture)
    with open(path, "rb") as file:
        data = file.read()
    name = (job.arguments.get("name") or "").strip() or picture["asset"]
    told = {
        "frames": frames,
        "meta": {
            "app": "Krita", "format": "RGBA8888", "scale": "1",
            "size": {"w": columns * width, "h": rows * height},
            "frameTags": [{"name": name, "from": 0, "to": len(frames) - 1,
                           "direction": "forward"}],
            "picture": {"bytes": len(data), "ends": data[-32:].hex()},
        },
    }
    beside = kit.inside(job.folder, "back", picture["asset"] + ".json")
    with open(job.scratch("sheet.json"), "w", encoding="utf-8") as file:
        json.dump(told, file)
    os.replace(job.scratch("sheet.json"), beside)
    kit.publish(path, job, picture)
    sheet.close()
    document.close()
    return ("%s is now a sheet of %d drawing%s, %d x %d pixels each in %d column%s, as the "
            "animation %s: %.2f seconds at %d frames a second." % (
                kit.label(picture), len(found), "" if len(found) == 1 else "s", width, height,
                columns, "" if columns == 1 else "s", name, shown_for / speed, speed))


def every(node):
    for child in node.childNodes():
        yield child
        yield from every(child)


kit.run("animation_to_sheet", animation_to_sheet)
