# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.krita-bridge.txt.
"""Take single frames of a sprite sheet out as pictures of their own."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cashel_job as kit  # noqa: E402


def grid(job, sheet):
    """The frames of a sheet cut in even cells, across then down."""
    columns = job.number("columns", 1, 1, 1024, True)
    rows = job.number("rows", 1, 1, 1024, True)
    margin = job.number("margin", 0, 0, 1024, True)
    spacing = job.number("spacing", 0, 0, 1024, True)
    wide = sheet.width - 2 * margin - (columns - 1) * spacing
    high = sheet.height - 2 * margin - (rows - 1) * spacing
    kit.require(wide >= columns and high >= rows and wide % columns == 0 and high % rows == 0,
                "A sheet of %d x %d pixels doesn't cut evenly into %d columns and %d rows with "
                "that margin and spacing." % (sheet.width, sheet.height, columns, rows))
    width, height = wide // columns, high // rows
    return [(margin + column * (width + spacing), margin + row * (height + spacing), width, height)
            for row in range(rows) for column in range(columns)]


def known(job, picture, sheet):
    """The frames the game has the sheet cut into."""
    kit.require(picture.get("sheet") == "out/%s.json" % picture["asset"],
                "The game has no frames for %s. Say how it is cut with columns and rows."
                % kit.label(picture))
    told = kit.read_json(kit.inside(job.folder, "out", picture["asset"] + ".json"), 4 << 20)
    listed = told.get("frames")
    listed = list(listed.values()) if isinstance(listed, dict) else listed
    boxes = []
    for one in listed if isinstance(listed, list) else []:
        kit.require(isinstance(one, dict) and isinstance(one.get("frame"), dict)
                    and one.get("rotated") is not True)
        box = tuple(one["frame"].get(key) for key in "xywh")
        kit.require(all(type(value) is int and value >= 0 for value in box))
        kit.require(box[2] > 0 and box[3] > 0 and box[0] + box[2] <= sheet.width
                    and box[1] + box[3] <= sheet.height)
        boxes.append(box)
    kit.require(boxes)
    return boxes


def cut_frames(job):
    picture = job.named(job.arguments.get("asset"))
    kit.require(picture is not None, "Name the sheet to cut as asset.")
    targets = job.arguments.get("assets") or []
    kit.require(isinstance(targets, list) and targets
                and len(set(map(str, targets))) == len(targets)
                and all(job.named(one) not in (None, picture) for one in targets),
                "List in assets the pictures to fill, each once, and never the sheet itself.")
    source = kit.opened(picture["path"], kit.label(picture))
    sheet = kit.pixels(source)
    cut = "columns" in job.arguments or "rows" in job.arguments
    boxes = grid(job, sheet) if cut else known(job, picture, sheet)
    chosen = job.arguments.get("frames")
    if chosen is None:
        chosen = list(range(len(targets)))
    kit.require(isinstance(chosen, list) and len(chosen) == len(targets),
                "Give one frame number for each picture in assets.")
    lines, made = [], []
    for number, asset in zip(chosen, targets):
        kit.require(type(number) is int and 0 <= number < len(boxes),
                    "The sheet has %d frames, numbered from 0 to %d." % (len(boxes), len(boxes) - 1))
        x, y, width, height = boxes[number]
        target = job.named(asset)
        document, layer = kit.blank("Frame", source, width, height)
        kit.fill(layer, sheet.part(x, y, width, height))
        made.append((kit.saved(document, job, target), target))
        document.close()
        lines.append("%s is frame %d (%d x %d pixels)." % (kit.label(target), number, width, height))
    source.close()
    for path, target in made:
        kit.publish(path, job, target)
    return " ".join(lines)


kit.run("cut_frames", cut_frames)
