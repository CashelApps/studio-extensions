# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.gimp-bridge.txt.
"""Resize one picture in a hidden GIMP and report the measured size."""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

METHODS = ("cubic", "nearest", "linear", "nohalo", "lohalo")


def target(width, height, arguments):
    """The new size from a percentage, or from a width, a height or both.

    With neither, as from the button, the picture is made half its size.
    """
    sides = job.given(arguments, "width") or job.given(arguments, "height")
    percent = job.number(arguments, "percent", 50, 1, 1000) if job.given(arguments, "percent") else 50.0
    # A percent left at its default of 50 counts as not given, so a size wins.
    job.require(not (sides and percent != 50),
                "Give a percent, or a width, a height or both, but not a percent and a size.")
    if not sides:
        scale = percent / 100
        return max(1, round(width * scale)), max(1, round(height * scale))
    keep = job.switch(arguments, "keep_shape", True)
    new_width = job.whole(arguments, "width", 0, 1, job.MOST_SIDE) if job.given(arguments, "width") else None
    new_height = job.whole(arguments, "height", 0, 1, job.MOST_SIDE) if job.given(arguments, "height") else None
    if not keep:
        job.require(new_width and new_height, "Give both a width and a height, or keep the shape.")
        return new_width, new_height
    # Fit inside the size given, keeping the picture's shape.
    scale = min(side / old for side, old in ((new_width, width), (new_height, height)) if side)
    return max(1, round(width * scale)), max(1, round(height * scale))


def resize(Gimp, _Gegl, image, arguments):
    width, height = image.get_width(), image.get_height()
    method = job.choice(arguments, "method", "cubic", METHODS)
    new_width, new_height = target(width, height, arguments)
    job.require(new_width <= job.MOST_SIDE and new_height <= job.MOST_SIDE
                and new_width * new_height <= job.MOST_PIXELS,
                f"{new_width} by {new_height} pixels is too big for Studio. "
                "Keep each side to 32,767 pixels and the whole to 67,108,864.")
    if (new_width, new_height) == (width, height):
        return f"already {width} by {height} pixels. No change.", False
    interpolation = {
        "nearest": Gimp.InterpolationType.NONE,
        "linear": Gimp.InterpolationType.LINEAR,
        "cubic": Gimp.InterpolationType.CUBIC,
        "nohalo": Gimp.InterpolationType.NOHALO,
        "lohalo": Gimp.InterpolationType.LOHALO,
    }[method]
    Gimp.context_push()
    try:
        Gimp.context_set_interpolation(interpolation)
        image.scale(new_width, new_height)
    finally:
        Gimp.context_pop()
    job.require((image.get_width(), image.get_height()) == (new_width, new_height),
                "GIMP did not finish resizing the picture.")
    return f"{width} by {height} pixels to {new_width} by {new_height}.", True


if __name__ == "__main__":
    job.run("resize_picture", resize,
            "GIMP could not resize this picture. Check the PNG and your local work folder.")
