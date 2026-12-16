# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.gimp-bridge.txt.
"""Read Studio hand-offs and publish complete PNGs in the assigned folder.

Written from scratch against GIMP 3's public libgimp documentation. Nothing
here comes from GIMP's own code or from any other GIMP connector.
"""

import json
import math
import os
import re
import struct
import tempfile
import time

PLUGIN = "cashel.gimp-bridge"
EDIT = "edit_in_gimp"
INVALID = "The picture hand-off is incomplete. Start the tool again from Studio."
SIGNATURE = b"\x89PNG\r\n\x1a\n"
# The largest picture Studio takes: each side and in all.
MOST_SIDE = 32767
MOST_PIXELS = 67108864
# How often an open session looks for a save, in seconds.
LOOK = 0.25


class Problem(Exception):
    """Only these plain, path-free messages may be shown in Studio."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)


def gimp():
    """GIMP's own modules. They exist only inside GIMP's Python."""
    import gi
    gi.require_version("Gimp", "3.0")
    gi.require_version("Gegl", "0.4")
    gi.require_version("Gio", "2.0")
    from gi.repository import Gegl, Gimp, Gio
    return Gimp, Gio, Gegl


def job_folder(given):
    """The job folder named on GIMP's command line, cross-checked with Studio's."""
    env = os.environ.get("CASHEL_BRIDGE_JOB")
    path = given or env
    require(isinstance(path, str) and os.path.isabs(path))
    # A GIMP installed as a Snap cannot see hidden folders in your home.
    require(os.path.isdir(path), "GIMP cannot reach Studio's job folder. "
            "A GIMP installed as a Snap cannot: use GIMP from gimp.org, Flatpak or your system's packages.")
    folder = os.path.realpath(path)
    require(not env or os.path.realpath(env) == folder)
    require(os.path.basename(os.path.dirname(folder)) == "jobs")
    require(re.fullmatch(r"[a-f0-9]{24}", os.path.basename(folder)))
    return folder


def plain(value):
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", value)


def checked(path):
    """Job and work roots are canonical. Reject links below either root."""
    require(os.path.normcase(os.path.realpath(path)) == os.path.normcase(path))
    return path


def read_json(path, limit):
    with open(checked(path), "rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit)
    value = json.loads(data)
    require(isinstance(value, dict))
    return value


def check_png(path):
    """A whole PNG within Studio's size limits. Returns its width and height."""
    message = "The PNG is incomplete or damaged."
    with open(checked(path), "rb") as file:
        header = file.read(33)
        size = os.fstat(file.fileno()).st_size
    require(len(header) == 33 and header[:8] == SIGNATURE and header[12:16] == b"IHDR", message)
    length, width, height = struct.unpack(">I4xII", header[8:24])
    require(length == 13 and size > 45, message)
    require(0 < width <= MOST_SIDE and 0 < height <= MOST_SIDE and width * height <= MOST_PIXELS,
            "The picture is too big for Studio: keep each side to 32,767 pixels and the whole to 67,108,864.")
    return width, height


def read_job(folder, tool):
    job = read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024)
    require(type(job.get("layout")) is int and job["layout"] == 1 and job.get("plugin") == PLUGIN)
    require(job.get("job") == os.path.basename(folder) and job.get("tool") == tool)
    require(job.get("way") == ("open" if tool == EDIT else "job"))
    require(plain(job.get("game")) and isinstance(job.get("arguments"), dict))
    entries = job.get("objects")
    require(isinstance(entries, list) and len(entries) == 1,
            "Choose exactly one picture and start this tool again.")
    root = os.path.dirname(os.path.dirname(folder))
    work = checked(os.path.join(root, "work", PLUGIN, job["game"]))
    require(isinstance(job.get("work"), str) and os.path.isabs(job["work"]))
    require(os.path.realpath(job["work"]) == work and os.path.isdir(work))
    job["work"] = work
    require(os.path.isdir(checked(os.path.join(folder, "back"))))
    entry = entries[0]
    require(isinstance(entry, dict) and entry.get("kind") == "image")
    asset = entry.get("asset")
    require(plain(asset))
    require(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I))
    require(entry.get("link") == job["game"] + "/" + asset)
    require(entry.get("file") == f"out/{asset}.png")
    require(entry.get("back") == f"back/{asset}.png")
    require(isinstance(entry.get("name"), str))
    require("content" not in entry or entry["content"] is None or isinstance(entry["content"], str))
    check_png(os.path.join(folder, entry["file"]))
    return job


def write_json(path, value):
    file = tempfile.NamedTemporaryFile("w", dir=os.path.dirname(path), delete=False, encoding="utf-8")
    try:
        with file:
            json.dump(value, file)
        publish(file.name, checked(path))
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


def publish(path, destination):
    """Move a finished file into place. Windows may hold the old one a moment."""
    for attempt in range(20):
        try:
            os.replace(path, destination)
            return
        except PermissionError:
            if attempt == 19:
                raise
            time.sleep(0.1)


def say(folder, says=None, problem=None):
    """Keep local paths, filenames from exceptions and tracebacks out of Studio."""
    write_json(os.path.join(folder, "said.json"), {"problem": problem} if problem else {"says": says})


def given(arguments, key):
    return arguments.get(key) is not None


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and math.isfinite(value) and least <= value <= most,
            f"Choose a number from {least} to {most} for {key}.")
    return float(value)


def whole(arguments, key, default, least, most):
    value = arguments.get(key, default)
    if type(value) is float and value.is_integer():
        value = int(value)
    require(type(value) is int and least <= value <= most,
            f"Choose a whole number from {least} to {most} for {key}.")
    return value


def switch(arguments, key, default):
    value = arguments.get(key, default)
    require(type(value) is bool, f"Choose true or false for {key}.")
    return value


def choice(arguments, key, default, options):
    value = arguments.get(key, default)
    require(value in options, f"Choose {key} from: {', '.join(options)}.")
    return value


def name_of(entry):
    return " ".join(entry["name"].split())[:100] or entry["asset"]


def kept_content(work, asset):
    try:
        note = read_json(os.path.join(work, asset + ".studio.json"), 4096)
        return note.get("content")
    except (OSError, ValueError, Problem):
        return None


def stamp(path):
    """A file's size and change time, or None when it isn't there."""
    try:
        info = os.stat(path)
    except OSError:
        return None
    return info.st_size, info.st_mtime_ns


def last_values(result, count):
    """libgimp's out values, without the leading success flag some calls add."""
    values = tuple(result) if isinstance(result, (tuple, list)) else (result,)
    return values[-count:]


def as_rgb(Gimp, image):
    """Colour tools and colour picks need an RGB picture."""
    if image.get_base_type() != Gimp.ImageBaseType.RGB:
        image.convert_rgb()


def only_layer(image):
    """A PNG that GIMP opens is one layer. Anything else is not Studio's picture."""
    layers = image.get_layers()
    require(len(layers) == 1, "GIMP opened this PNG as more than one layer. Flatten it in Studio first.")
    return layers[0]


def flattened(Gimp, image):
    """Leave one layer that holds exactly what shows, as the PNG will."""
    floating = image.get_floating_sel()
    if floating is not None:
        Gimp.floating_sel_anchor(floating)
    layers = image.get_layers()
    require(any(layer.get_visible() for layer in layers), "Show at least one layer, then save again.")
    if len(layers) == 1 and image.get_base_type() == Gimp.ImageBaseType.INDEXED:
        return layers[0]
    picture = Gimp.Layer.new_from_visible(image, image, "Picture")
    image.insert_layer(picture, None, 0)
    for layer in layers:
        image.remove_layer(layer)
    return picture


def export_png(Gimp, Gio, image, folder, entry):
    """Publish only a complete PNG. The image is the caller's own to change."""
    saving = os.path.join(folder, "saving-" + entry["asset"] + ".png")
    try:
        flattened(Gimp, image)
        if (image.get_base_type() != Gimp.ImageBaseType.INDEXED
                and image.get_precision() != Gimp.Precision.U8_NON_LINEAR):
            image.convert_precision(Gimp.Precision.U8_NON_LINEAR)
        size = image.get_width(), image.get_height()
        Gimp.file_save(Gimp.RunMode.NONINTERACTIVE, image, Gio.File.new_for_path(saving), None)
        require(check_png(saving) == size, "GIMP did not finish writing the PNG.")
        publish(saving, checked(os.path.join(folder, entry["back"])))
        return size
    finally:
        if os.path.exists(saving):
            os.unlink(saving)


def run(given_folder, tool, change, failed):
    """Run one hidden job on one picture and say what happened.

    `change(Gimp, Gegl, image, arguments)` changes the picture and returns
    the words to say and whether anything changed.
    """
    folder = job_folder(given_folder)
    try:
        handoff = read_job(folder, tool)
        Gimp, Gio, Gegl = gimp()
        entry = handoff["objects"][0]
        source = Gio.File.new_for_path(os.path.join(folder, entry["file"]))
        image = Gimp.file_load(Gimp.RunMode.NONINTERACTIVE, source)
        require(image is not None, "GIMP could not open the PNG.")
        try:
            image.undo_disable()
            words, changed = change(Gimp, Gegl, image, handoff["arguments"])
            if changed:
                export_png(Gimp, Gio, image, folder, entry)
        finally:
            image.delete()
        say(folder, says=f"{name_of(entry)}: {words}")
    except Exception as error:
        message = str(error) if isinstance(error, Problem) else failed
        say(folder, problem=message)
        raise RuntimeError(message) from None
