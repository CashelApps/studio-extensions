# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Put one of Krita's filters on pictures."""

import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cashel_job as kit  # noqa: E402

# Each filter by a plain name: Krita's own name for it, then what it takes,
# by our name: the usual value, the least, the most, whether it is a whole
# number, and Krita's own names for it. `fixed` are values of Krita's that
# are always the same.
FILTERS = {
    "blur": {
        "krita": "gaussian blur",
        "takes": {"radius": (2, 0.5, 100, False, ("horizRadius", "vertRadius"))},
        "fixed": {"lockAspect": True},
    },
    "sharpen": {
        "krita": "unsharp",
        "takes": {
            "amount": (0.5, 0.05, 5, False, ("amount",)),
            "radius": (1, 1, 20, True, ("halfSize",)),
        },
        "fixed": {"threshold": 0, "lightnessOnly": True},
    },
    "colour": {
        "krita": "hsvadjustment",
        "takes": {
            "hue": (0, -180, 180, True, ("h",)),
            "saturation": (0, -100, 100, True, ("s",)),
            "lightness": (0, -100, 100, True, ("v",)),
        },
        "fixed": {"type": 1, "colorize": False},
    },
    "tint": {
        "krita": "hsvadjustment",
        "takes": {
            "hue": (30, 0, 360, True, ("h",)),
            "saturation": (50, 0, 100, True, ("s",)),
            "lightness": (0, -100, 100, True, ("v",)),
        },
        "fixed": {"type": 1, "colorize": True},
    },
    "grey": {"krita": "desaturate", "takes": {}, "fixed": {"type": 1}},
    "invert": {"krita": "invert", "takes": {}, "fixed": {}},
    "posterise": {
        "krita": "posterize",
        "takes": {"steps": (6, 2, 128, True, ("steps",))},
        "fixed": {},
    },
    "pixelate": {
        "krita": "pixelize",
        "takes": {"size": (8, 2, 256, True, ("pixelWidth", "pixelHeight"))},
        "fixed": {},
    },
    "oil_paint": {
        "krita": "oilpaint",
        "takes": {
            "brush": (4, 1, 20, True, ("brushSize",)),
            "smooth": (30, 10, 255, True, ("smooth",)),
        },
        "fixed": {},
    },
    "normal_map": {
        "krita": "height to normal",
        "takes": {"radius": (1, 1, 20, False, ("horizRadius", "vertRadius"))},
        "fixed": {"lockAspect": True, "type": "sobol", "channelToConvert": 0},
        # It reads one colour as the height, so every colour is made the
        # same first: how bright the picture is.
        "first": "grey",
    },
}
# Krita's own names for how far past a pixel a filter looks, in pixels, with
# the most taken here. A block is as wide as it says, so never nothing.
REACHES = ("horizRadius", "vertRadius", "halfWidth", "halfHeight", "halfSize", "irisRadius",
           "blurLength", "blurAmount", "windowsize", "brushSize", "horizontalamplitude",
           "verticalamplitude")
BLOCKS = ("pixelWidth", "pixelHeight")
MOST_REACH = 1000
# How many small copies Krita divides a picture's width and height into, so
# never none.
TILES = ("numberOfTiles",)
MOST_TILES = 32
# How much further than that a repeating picture is drawn on each side.
# Krita rounds a blur's reach up, and some filters say none.
EDGE = 32
# The most pixels of a repeating picture with those sides.
MOST_DRAWN = kit.MOST_PIXELS * 5 // 4


def listed(words, last="and"):
    words = list(words)
    return words[0] if len(words) == 1 else "%s %s %s" % (", ".join(words[:-1]), last, words[-1])


def ours(job, name, asked):
    """Krita's name and settings for one of FILTERS."""
    known = FILTERS[name]
    settings, told = dict(known["fixed"]), []
    for key in asked:
        kit.require(key in known["takes"], "%s takes %s, not %s." % (
            name, listed(known["takes"]) if known["takes"] else "no settings", key))
    for key, (usual, least, most, whole, theirs) in known["takes"].items():
        value = job.number(key, usual, least, most, whole, asked)
        told.append("%s %g" % (key, value))
        for one in theirs:
            settings[one] = value
    return known["krita"], settings, told


# What a setting kept as words may be given.
PLAIN = re.compile(r"[\w ,.#+-]{0,200}", re.ASCII)
KINDS = {bool: "true or false", int: "a whole number", float: "a number", str: "words"}


def theirs(name, asked):
    """A filter by Krita's own name, with Krita's own settings, each of
    the kind Krita has it as."""
    known = kit.krita().filter(name)
    kit.require(known is not None and name in kit.krita().filters(),
                "Krita has no filter called %s. Choose %s, or one of Krita's own: %s."
                % (name, listed(FILTERS, "or"), ", ".join(kit.krita().filters())))
    has = known.configuration().properties()
    settings, told = {}, []
    for key, value in asked.items():
        kit.require(key in has, "Krita's %s has no setting called %s. It has %s." % (
            name, key, listed(sorted(has)[:40]) if has else "none"))
        usual = has[key]
        # A file's name would have Krita read any file, and the others
        # aren't a plain value.
        kit.require(type(usual) in KINDS and key != "filename",
                    "Krita's %s keeps %s as something a call can't give it. Leave it out."
                    % (name, key))
        if isinstance(usual, bool) or isinstance(value, bool):
            ok = isinstance(usual, bool) and isinstance(value, bool)
        elif isinstance(usual, (int, float)):
            ok = isinstance(value, (int, float)) and abs(value) <= 1e6
            ok = ok and (type(usual) is float or value == int(value))
        else:
            ok = isinstance(usual, str) and isinstance(value, str)
        kit.require(ok, "Krita's %s keeps %s as %s. Give it one of that kind." % (
            name, key, KINDS[type(usual)]))
        # Words can name a file for Krita to read, by its path or inside
        # settings of their own.
        kit.require(not isinstance(value, str) or PLAIN.fullmatch(value),
                    "Give %s as plain words: letters, digits, spaces and , . _ # + -, at most 200."
                    % key)
        if key in REACHES or key in BLOCKS or key in TILES:
            least, most = 0 if key in REACHES else 1, MOST_TILES if key in TILES else MOST_REACH
            kit.require(least <= value <= most, "Choose from %d to %d for %s." % (
                least, most, key))
        settings[key] = int(value) if type(usual) is int else value
        told.append("%s %s" % (key, value))
    return name, settings, told


def sides(krita_name, settings):
    """How many more pixels a repeating picture is drawn with on its left
    and right, and above and under it, for this filter: past what it looks
    at, and in whole blocks, so a filter that works in blocks starts one
    at the picture's own corner."""
    # Krita drops the settings with the filter they are of, so keep it.
    known = kit.krita().filter(krita_name)
    has = dict(known.configuration().properties(), **settings)
    edge = EDGE + math.ceil(max([0] + [has[key] for key in REACHES if key in has]))
    return [math.ceil(edge / block) * block for block in (has.get(key, 1) for key in BLOCKS)]


def put(krita_name, settings, layer, whole, label):
    """Puts one filter on the whole of a layer."""
    chosen = kit.krita().filter(krita_name)
    kit.require(chosen is not None, "This Krita has no filter called %s." % krita_name)
    configuration = chosen.configuration()
    for key, value in settings.items():
        configuration.setProperty(key, value)
    chosen.setConfiguration(configuration)
    kit.require(chosen.apply(layer, 0, 0, whole.width, whole.height) is not False,
                "Krita could not put %s on %s." % (krita_name, label))


def filter_picture(job):
    name = job.arguments.get("filter")
    asked = job.arguments.get("settings") or {}
    kit.require(isinstance(name, str) and isinstance(asked, dict), "Name a filter.")
    krita_name, settings, told = ours(job, name, asked) if name in FILTERS else theirs(name, asked)
    repeats = job.arguments.get("repeats") is True
    lines = []
    for picture in job.pictures:
        label = kit.label(picture)
        source = kit.opened(picture["path"], label)
        before = kit.pixels(source)
        # Past its sides a repeating picture shows its other side, so what
        # a filter makes of its edges still meets when it repeats.
        across, down = sides(krita_name, settings) if repeats else (0, 0)
        kit.require((before.width + 2 * across) * (before.height + 2 * down) <= MOST_DRAWN
                    or not repeats, "%s is too large to put %s on as a picture that repeats. "
                    "Use a smaller picture or a smaller setting, or leave out repeats." % (label, name))
        whole = before.repeated(across, down) if repeats else before
        document, layer = kit.blank("Filter", source, whole.width, whole.height)
        kit.fill(layer, whole)
        kit.finished(document)
        first = FILTERS.get(name, {}).get("first")
        if first:
            put(*ours(job, first, {})[:2], layer, whole, label)
        put(krita_name, settings, layer, whole, label)
        kit.finished(document)
        if repeats:
            document.crop(across, down, before.width, before.height)
            kit.finished(document)
        same = kit.pixels(document).data == before.data
        kit.publish(kit.saved(document, job, picture), job, picture)
        document.close()
        source.close()
        lines.append("%s: %s." % (label, "looks the same as before" if same else "done"))
    return "Put %s%s on %s" % (
        name, " (%s)" % ", ".join(told) if told else "", " ".join(lines))


kit.run("filter_picture", filter_picture)
