# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Make a picture repeat with no seam."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cashel_job as kit  # noqa: E402


def step(first, second):
    """How far apart two lines of pixels are, on average, out of 255."""
    return sum(abs(a - b) for a, b in zip(first, second)) / max(1, len(first))


def seams(picture):
    """The step across the picture's sides and across its top and bottom
    when it repeats."""
    size, long = picture.size, picture.width * picture.size
    wide = 1 if size == 4 else 2
    # The high byte of each colour: enough to tell a seam by.
    colours = [wide * at + wide - 1 for at in range(3)]
    left, right = bytearray(), bytearray()
    for colour in colours:
        left += picture.data[colour::long]
        right += picture.data[long - size + colour::long]
    top, bottom = bytearray(), bytearray()
    for colour in colours:
        top += picture.data[colour:long:size]
        bottom += picture.data[len(picture.data) - long + colour::size]
    return max(step(left, right), step(top, bottom))


def ramp(length, share):
    """How much of the picture itself shows along one side: none at each
    end, where its own other half does, and all of it from `share` of the
    side in. That is before the middle, where the two ends of the other
    half meet."""
    blend = max(2, min(share * length, length // 2 - 1))
    values = []
    for at in range(length):
        near = min(at, length - 1 - at)
        part = min(1.0, near / blend)
        values.append(round(255 * part * part * (3 - 2 * part)))
    return values


def blended(document, layer, across, share):
    """Lays the picture over itself moved by half, so its two ends meet in
    the middle, under it, and fades it out towards both ends."""
    picture = kit.pixels(document)
    width, height = picture.width, picture.height
    if across:
        under = picture.rolled(width // 2, 0)
        mask = bytes(ramp(width, share)) * height
    else:
        under = picture.rolled(0, height // 2)
        mask = b"".join(bytes([value]) * width for value in ramp(height, share))
    kit.fill(layer, under)
    top = kit.paint(document, "Picture")
    kit.fill(top, picture)
    fade = document.createTransparencyMask("Fade")
    top.addChildNode(fade, None)
    fade.setPixelData(mask, 0, 0, width, height)
    kit.finished(document)
    made = kit.pixels(document)
    top.remove()
    kit.fill(layer, made)
    kit.finished(document)


def make_tile(job):
    share = job.number("blend", 0.25, 0.02, 0.5)
    lines = []
    for picture in job.pictures:
        name = kit.label(picture)
        source = kit.opened(picture["path"], name)
        before = kit.pixels(source)
        kit.require(min(before.width, before.height) >= 8,
                    "%s is too small to blend. Use a picture at least 8 pixels wide and high." % name)
        kit.require(before.solid(),
                    "%s has see-through parts, so its edges can't be blended. "
                    "Use a picture that fills its whole square." % name)
        document, layer = kit.blank("Tile", source, before.width, before.height)
        kit.fill(layer, before)
        kit.finished(document)
        # Sideways first, then up and down: what the first made to meet
        # still does after the second, which moves whole rows.
        blended(document, layer, True, share)
        blended(document, layer, False, share)
        kit.publish(kit.saved(document, job, picture), job, picture)
        lines.append("%s now repeats: the step across its edges went from %.1f to %.1f of 255."
                     % (name, seams(before), seams(kit.pixels(document))))
        document.close()
        source.close()
    return " ".join(lines)


kit.run("make_tile", make_tile)
