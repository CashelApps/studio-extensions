# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Build a picture up from layers, and keep them for the next change."""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cashel_job as kit  # noqa: E402

BASE = "Picture"
MOST_LAYERS = 32
# How a layer mixes with what is under it, and Krita's own name for it.
BLENDS = {
    "normal": "normal", "multiply": "multiply", "screen": "screen", "overlay": "overlay",
    "add": "add", "darken": "darken", "lighten": "lighten", "soft_light": "soft_light_svg",
    "hard_light": "hard_light", "dodge": "dodge", "burn": "burn", "difference": "diff",
    "colour": "color", "hue": "hue", "saturation": "saturation",
}
KNOWN = {"name", "asset", "colour", "blend", "opacity", "x", "y", "width", "height",
         "inside", "pixel_art", "remove"}


def colour(words):
    """`#rrggbb` as a pixel's blue, green and red."""
    match = re.fullmatch(r"#([0-9a-fA-F]{6})", words) if isinstance(words, str) else None
    kit.require(match, "Write a colour as # and six letters or digits, such as #3a5f2c.")
    value = int(match.group(1), 16)
    return value & 255, value >> 8 & 255, value >> 16


def filled(words, width, height, size):
    parts = colour(words) + (255,)
    # A 16-bit colour is the 8-bit one said twice.
    pixel = b"".join(bytes([part]) * (size // 4) for part in parts)
    return kit.Pixels(pixel * (width * height), width, height, size)


def looks(job, asked, document):
    """The pixels of a layer that shows another picture, at the size asked."""
    other = job.named(asked["asset"])
    kit.require(other is not None, "Name each picture a layer shows in assets as well.")
    source = kit.opened(other["path"], kit.label(other))
    if source.colorDepth() != document.colorDepth():
        kit.require(source.setColorSpace(kit.MODEL, document.colorDepth(), document.colorProfile()),
                    "Krita could not match the colours of %s." % kit.label(other))
        kit.finished(source)
    width = job.number("width", None, 1, 8192, True, asked)
    height = job.number("height", None, 1, 8192, True, asked)
    if width or height:
        # One side alone keeps the picture's shape.
        width = width or max(1, round(source.width() * height / source.height()))
        height = height or max(1, round(source.height() * width / source.width()))
        kit.require(width * height <= kit.MOST_PIXELS, "That size is too large for a layer.")
        way = "NearestNeighbor" if asked.get("pixel_art") is True else "Bicubic"
        source.scaleImage(width, height, int(source.xRes()), int(source.yRes()), way)
        kit.finished(source)
    shown = kit.pixels(source)
    source.close()
    return shown


def set_up(job, layer, asked, document, new, places):
    """Gives a layer what the call asks of it, and leaves the rest.
    `places` holds where each layer was put, by its name."""
    width, height = document.width(), document.height()
    was = places.get(layer.name(), [0, 0])
    x = job.number("x", was[0], -8192, 8192, True, asked)
    y = job.number("y", was[1], -8192, 8192, True, asked)
    if "asset" in asked or "colour" in asked:
        kit.require(not ("asset" in asked and "colour" in asked),
                    "A layer shows a picture or a colour, not both.")
        shows = (looks(job, asked, document) if "asset" in asked else
                 filled(asked["colour"], width, height, kit.PIXEL[document.colorDepth()]))
        if not new:
            old = layer.bounds()
            if old.width() > 0:
                empty = bytes(old.width() * old.height() * shows.size)
                layer.setPixelData(empty, old.x(), old.y(), old.width(), old.height())
            layer.move(0, 0)
        kit.fill(layer, shows, x, y)
    elif [x, y] != was:
        at = layer.position()
        layer.move(at.x() + x - was[0], at.y() + y - was[1])
    places[layer.name()] = [x, y]
    if "blend" in asked:
        kit.require(asked["blend"] in BLENDS, "Choose a blend from %s." % ", ".join(BLENDS))
        layer.setBlendingMode(BLENDS[asked["blend"]])
    if "opacity" in asked:
        layer.setOpacity(round(255 * job.number("opacity", 1, 0, 1, False, asked)))
    # Paint over a sprite stays on the sprite unless told otherwise.
    if new or "inside" in asked:
        layer.setInheritAlpha(asked.get("inside", "colour" in asked) is True)


def described(layer):
    if layer.name() == BASE:
        return BASE
    blend = next((ours for ours, theirs in BLENDS.items() if theirs == layer.blendingMode()),
                 layer.blendingMode())
    return "%s (%s, %d%%)" % (layer.name(), blend, round(layer.opacity() / 2.55))


def start(job, picture):
    """The layered document kept from before, while the picture is still
    what came of it, or a new one with the picture at the bottom; where
    its layers were put; and whether older layers were left behind."""
    kept, note = job.kept(picture, ".kra"), job.kept(picture, ".layers.json")
    try:
        told = kit.read_json(note, 65536)
    except (OSError, ValueError, kit.Problem):
        told = {}
    source = kit.opened(picture["path"], kit.label(picture))
    whole = kit.pixels(source)
    places = told.get("places")
    ours = told.get("made") == kit.digest(whole) and isinstance(places, dict)
    if ours and os.path.isfile(kept):
        document = kit.krita().openDocument(kept)
        if document is not None:
            document.setBatchmode(True)
            kit.finished(document)
            source.close()
            return document, places, False
    document, layer = kit.blank(BASE, source, whole.width, whole.height)
    kit.fill(layer, whole)
    source.close()
    return document, {}, os.path.isfile(kept)


def layer_picture(job):
    picture = job.named(job.arguments.get("asset"))
    kit.require(picture is not None, "Name the picture to build as asset.")
    asked = job.arguments.get("layers")
    kit.require(isinstance(asked, list) and 1 <= len(asked) <= MOST_LAYERS,
                "Give from 1 to %d layers, the lowest first." % MOST_LAYERS)
    document, places, again = start(job, picture)
    since = (" The picture has changed in the game since its layers were last built, so they "
             "are started again from the picture as it is now.") if again else ""
    for one in asked:
        kit.require(isinstance(one, dict) and isinstance(one.get("name"), str)
                    and 1 <= len(one["name"].strip()) <= 60, "Give each layer a name.")
        unknown = sorted(set(one) - KNOWN)
        kit.require(not unknown, "A layer has no %s." % ", ".join(unknown))
        name = one["name"].strip()
        kit.require(name != BASE, "The layer named %s is the picture itself. Choose another name." % BASE)
        layer = next((node for node in document.topLevelNodes() if node.name() == name), None)
        if one.get("remove") is True:
            kit.require(layer is not None, "There is no layer called %s to take out.%s" % (name, since))
            layer.remove()
            places.pop(name, None)
            continue
        new = layer is None
        if new:
            kit.require("asset" in one or "colour" in one,
                        "The layer %s is new, so give it an asset or a colour to show.%s" % (name, since))
            kit.require(len(document.topLevelNodes()) <= MOST_LAYERS,
                        "A picture here holds at most %d layers." % MOST_LAYERS)
            layer = kit.paint(document, name)
        set_up(job, layer, one, document, new, places)
    kit.finished(document)
    path = kit.saved(document, job, picture)
    layered = job.scratch("layers.kra")
    kit.require(document.saveAs(layered) and os.path.isfile(layered),
                "Krita could not keep the layers. Nothing was changed.")
    says = "%s, from the bottom up: %s." % (
        kit.label(picture), ", ".join(described(node) for node in document.topLevelNodes())) + since
    document.close()
    os.replace(layered, job.kept(picture, ".kra"))
    # Read back as the next job reads it.
    made = kit.opened(path, kit.label(picture))
    note = {"made": kit.digest(kit.pixels(made)), "places": places}
    made.close()
    kit.write_json(job.kept(picture, ".layers.json"), note)
    kit.publish(path, job, picture)
    return says


kit.run("layer_picture", layer_picture)
