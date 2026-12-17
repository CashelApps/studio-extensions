# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.gimp-bridge.txt.
"""Get one picture ready for a game in a hidden GIMP.

Make its background see-through, trim the empty edges, or cut it to fewer
colours, in that order.
"""

import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

HEX = re.compile(r"#[0-9A-Fa-f]{6}")


def same(first, second):
    """Whether two colours are the same, allowing only for rounding.

    The tolerance is left to GIMP's own selection from each corner, so a
    corner of a different colour never starts one.
    """
    return all(abs(a - b) <= 1e-6 for a, b in zip(first, second))


def rgba(color):
    return tuple(job.last_values(color.get_rgba(), 4))


def clear_background(Gimp, image, layer):
    """Make the area joined to the corners see-through, where it matches the top left.

    Each corner of exactly the top left's colour starts a selection, which
    GIMP grows by the tolerance set in its context.
    """
    width, height = image.get_width(), image.get_height()
    corner = layer.get_pixel(0, 0)
    first = rgba(corner)
    if first[3] <= 0:
        return None
    operation = Gimp.ChannelOps.REPLACE
    for x, y in ((0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)):
        if (x, y) == (0, 0) or same(first, rgba(layer.get_pixel(x, y))):
            image.select_contiguous_color(operation, layer, x, y)
            operation = Gimp.ChannelOps.ADD
    return "made the background see-through"


def clear_colour(Gimp, Gegl, image, layer, colour):
    """Make every pixel of one colour see-through, wherever it is."""
    image.select_color(Gimp.ChannelOps.REPLACE, layer, Gegl.Color.new(colour.lower()))
    return f"made {colour.lower()} see-through"


def see_through(Gimp, Gegl, image, layer, transparent, tolerance):
    if not layer.has_alpha():
        layer.add_alpha()
    Gimp.context_push()
    try:
        Gimp.context_set_sample_threshold(tolerance)
        Gimp.context_set_sample_merged(False)
        Gimp.context_set_sample_criterion(Gimp.SelectCriterion.COMPOSITE)
        Gimp.context_set_sample_transparent(False)
        Gimp.context_set_diagonal_neighbors(False)
        Gimp.context_set_antialias(False)
        Gimp.context_set_feather(False)
        if transparent == "background":
            words = clear_background(Gimp, image, layer)
            if words is None:
                return "the background was already see-through", False
        else:
            words = clear_colour(Gimp, Gegl, image, layer, transparent)
        # An empty selection would let GIMP clear the whole picture.
        if Gimp.Selection.is_empty(image):
            return "found no pixels of that colour", False
        layer.edit_clear()
        Gimp.Selection.none(image)
        return words, True
    finally:
        Gimp.context_pop()


def trim(Gimp, image, layer):
    width, height = image.get_width(), image.get_height()
    image.select_item(Gimp.ChannelOps.REPLACE, layer)
    try:
        job.require(not Gimp.Selection.is_empty(image),
                    "The picture is wholly see-through, so trimming would leave nothing.")
        x1, y1, x2, y2 = job.last_values(Gimp.Selection.bounds(image), 4)
    finally:
        Gimp.Selection.none(image)
    if (x1, y1, x2, y2) == (0, 0, width, height):
        return "had no empty edges to trim", False
    image.crop(x2 - x1, y2 - y1, x1, y1)
    return f"trimmed from {width} by {height} pixels to {x2 - x1} by {y2 - y1}", True


def indexed(Gimp, image, colours, dither):
    """Cut the picture to a palette GIMP makes for it."""
    method = Gimp.ConvertDitherType.FS if dither else Gimp.ConvertDitherType.NONE
    try:
        image.convert_indexed(method, Gimp.ConvertPaletteType.GENERATE, colours, False, True, None)
    except TypeError:
        # Some GIMP 3 releases name the palette by text rather than as a palette.
        image.convert_indexed(method, Gimp.ConvertPaletteType.GENERATE, colours, False, True, "")
    job.require(image.get_base_type() == Gimp.ImageBaseType.INDEXED,
                "GIMP did not finish cutting the colours.")
    return f"cut to at most {colours} colours" + (" with dithering" if dither else ""), True


def tidy(Gimp, Gegl, image, arguments):
    transparent = arguments.get("transparent")
    job.require(transparent is None or transparent == "background"
                or (isinstance(transparent, str) and HEX.fullmatch(transparent)),
                "Choose background, or a colour written as #rrggbb, for transparent.")
    tolerance = job.number(arguments, "tolerance", 0, 0, 100)
    colours = job.whole(arguments, "colours", 2, 2, 256) if job.given(arguments, "colours") else None
    dither = job.switch(arguments, "dither", False)
    # A setting left at its default counts as not chosen, so an assistant that
    # sends the defaults back gets what the button gets.
    if transparent is None and not job.switch(arguments, "trim", False) and colours is None:
        # With nothing chosen, as from the button, cut the picture out.
        # trim set to false keeps the edges.
        transparent = "background"
        cut = job.switch(arguments, "trim", True)
    else:
        cut = job.switch(arguments, "trim", False)
    job.require(colours is not None or not dither, "Dithering goes with colours. Give colours too.")
    job.require(transparent is not None or tolerance == 0,
                "Tolerance goes with transparent. Give transparent too.")
    job.as_rgb(Gimp, image)
    layer = job.only_layer(image)
    done, changed = [], False
    if transparent is not None:
        words, did = see_through(Gimp, Gegl, image, layer, transparent, tolerance / 100)
        done.append(words)
        changed = changed or did
    if cut:
        words, did = trim(Gimp, image, layer)
        done.append(words)
        changed = changed or did
    if colours is not None:
        words, did = indexed(Gimp, image, colours, dither)
        done.append(words)
        changed = changed or did
    words = "; ".join(done)
    if not changed:
        return words + ". No change.", False
    return words + f". Now {image.get_width()} by {image.get_height()} pixels.", True


if __name__ == "__main__":
    job.run("tidy_picture", tidy,
            "GIMP could not tidy this picture. Check the PNG and your local work folder.")
