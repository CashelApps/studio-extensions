# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""Read Studio hand-offs and publish complete GLBs in the assigned folder.

Written from scratch. It uses only Python's own modules, so the same code
runs in the Substance app's Python and in the plugin's tests.
"""

import hashlib
import json
import math
import os
import re
import struct
import tempfile
import time

PLUGIN = "cashel.substance-designer-bridge"
EDIT = "edit_in_designer"
INVALID = "The model hand-off is incomplete. Start the tool again from Studio."
MOST_GLB = 512 * 1024 * 1024


class Problem(Exception):
    """Only these plain, path-free messages may be shown in Studio."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)


def job_folder():
    """The job folder Studio names in CASHEL_BRIDGE_JOB.

    The folder only ever comes through this setting and is never pasted
    into code or a command line.
    """
    path = os.environ.get("CASHEL_BRIDGE_JOB")
    require(isinstance(path, str) and os.path.isabs(path) and os.path.isdir(path))
    folder = os.path.realpath(path)
    require(os.path.basename(os.path.dirname(folder)) == "jobs")
    require(re.fullmatch(r"[a-f0-9]{24}", os.path.basename(folder)))
    return folder


def hidden_folder():
    """The folder of a background job, never of a window opened for the person.

    A background job's script ends the app when it is done. Started in the
    window Studio opened to work in, it must leave that window alone.
    """
    folder = job_folder()
    require(read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024).get("way") == "job")
    return folder


def plain(value):
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", value)


def checked(path):
    """Job and work roots are canonical. Reject links below either root."""
    require(os.path.normcase(os.path.realpath(path)) == os.path.normcase(path))
    return path


def same_file(one, two):
    return bool(one) and bool(two) and (
        os.path.normcase(os.path.realpath(one)) == os.path.normcase(os.path.realpath(two)))


def read_json(path, limit):
    with open(checked(path), "rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit)
    value = json.loads(data)
    require(isinstance(value, dict))
    return value


def check_glb(path):
    """A self-contained GLB: no tool may be asked to read other files."""
    message = "Use a self-contained GLB with its buffers and textures embedded."
    with open(checked(path), "rb") as file:
        header = file.read(20)
        require(len(header) == 20, message)
        magic, version, size, length, kind = struct.unpack("<4sIII4s", header)
        require(magic == b"glTF" and version == 2 and kind == b"JSON", message)
        require(size == os.fstat(file.fileno()).st_size and size <= MOST_GLB, message)
        require(0 < length <= min(size - 20, 64 * 1024 * 1024), message)
        document = json.loads(file.read(length))
    require(isinstance(document, dict), message)
    for group in ("buffers", "images"):
        resources = document.get(group, [])
        require(isinstance(resources, list) and all(isinstance(one, dict) for one in resources), message)
    # An extension can name a file too, so every part of the document is looked at.
    left = [document]
    while left:
        value = left.pop()
        if isinstance(value, dict):
            uri = value.get("uri", "data:;base64,")
            require(isinstance(uri, str) and uri.startswith("data:") and ";base64," in uri, message)
            left.extend(value.values())
        elif isinstance(value, list):
            left.extend(value)


def read_job(folder, tool):
    job = read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024)
    require(type(job.get("layout")) is int and job["layout"] == 1 and job.get("plugin") == PLUGIN)
    require(job.get("job") == os.path.basename(folder) and job.get("tool") == tool)
    require(job.get("way") == ("open" if tool == EDIT else "job"))
    require(plain(job.get("game")) and isinstance(job.get("arguments"), dict))
    entries = job.get("objects")
    require(isinstance(entries, list) and len(entries) == 1,
            "Choose exactly one model and start this tool again.")
    root = os.path.dirname(os.path.dirname(folder))
    work = checked(os.path.join(root, "work", PLUGIN, job["game"]))
    require(isinstance(job.get("work"), str) and os.path.isabs(job["work"]))
    require(os.path.realpath(job["work"]) == work and os.path.isdir(work))
    job["work"] = work
    require(os.path.isdir(checked(os.path.join(folder, "back"))))
    entry = entries[0]
    require(isinstance(entry, dict) and entry.get("kind") == "model")
    asset = entry.get("asset")
    require(plain(asset))
    require(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I))
    require(entry.get("link") == job["game"] + "/" + asset)
    require(entry.get("file") == f"out/{asset}.glb")
    require(entry.get("back") == f"back/{asset}.glb")
    require(isinstance(entry.get("name"), str))
    require("content" not in entry or entry["content"] is None or isinstance(entry["content"], str))
    check_glb(os.path.join(folder, entry["file"]))
    return job


def read_bytes(path, limit=MOST_GLB):
    with open(checked(path), "rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit, "The model is too big for Studio.")
    return data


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


def write_bytes(path, data):
    """Write a whole file beside its place, then move it there in one step."""
    file = tempfile.NamedTemporaryFile("wb", dir=os.path.dirname(path), delete=False)
    try:
        with file:
            file.write(data)
        publish(file.name, checked(path))
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


def write_json(path, value):
    write_bytes(path, json.dumps(value).encode("utf-8"))


def say(folder, says=None, problem=None):
    """Keep local paths, filenames from exceptions and tracebacks out of Studio."""
    write_json(os.path.join(folder, "said.json"), {"problem": problem} if problem else {"says": says})


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and math.isfinite(value) and least <= value <= most,
            f"Choose a number from {least} to {most} for {key}.")
    return float(value)


def switch(arguments, key, default):
    value = arguments.get(key, default)
    require(type(value) is bool, f"Choose true or false for {key}.")
    return value


def choice(arguments, key, default, options):
    value = arguments.get(key, default)
    require(value in options, f"Choose {key} from: {', '.join(str(o) for o in options)}.")
    return value


def words(arguments, key, most=80):
    """An optional short piece of text, such as a material's name."""
    value = arguments.get(key)
    if value is None:
        return None
    require(isinstance(value, str) and value.strip() and len(value) <= most
            and not re.search(r"[\x00-\x1f]", value),
            f"Write {key} as a short name of at most {most} characters.")
    return " ".join(value.split())


def colour(arguments, key, default):
    """A colour written #RRGGBB, as three numbers from 0 to 1."""
    value = arguments.get(key, default)
    require(isinstance(value, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}", value),
            f"Write {key} as a colour such as #8A5A3C.")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (1, 3, 5))


def name_of(entry):
    return " ".join(entry["name"].split())[:100] or entry["asset"]


def note_path(work, asset):
    return os.path.join(work, asset + ".studio.json")


def shape_path(work, asset):
    return os.path.join(work, asset + ".shape.json")


def read_note(path):
    """A small note kept beside a working file, or nothing."""
    try:
        return read_json(path, 4096)
    except (OSError, ValueError, Problem):
        return {}


def fits(work, entry, shape):
    """Whether the kept project still belongs to this model.

    It does when the model is the one Studio last said it kept (Studio
    rewrites that note after each save it takes), or when its shape is the
    one the project was painted on (the plugin's own note), so a model
    whose only change was its maps keeps its paint.
    """
    content = entry.get("content")
    kept = read_note(note_path(work, entry["asset"])).get("content")
    painted = read_note(shape_path(work, entry["asset"])).get("shape")
    return bool((content and kept == content) or (shape and painted == shape))


def keep_notes(work, entry, shape):
    """Say which model and shape the working project was made for."""
    write_json(note_path(work, entry["asset"]), {"content": entry.get("content")})
    write_json(shape_path(work, entry["asset"]), {"shape": shape})


def keep_previous(path, job_id):
    """Move a working file that no longer fits beside itself, never over another."""
    if not os.path.lexists(path):
        return False
    stem, ending = os.path.splitext(path)
    previous = f"{stem}-previous-{job_id}{ending}"
    require(os.path.isfile(path) and not os.path.lexists(previous))
    os.rename(path, previous)
    return True


def put_back(path, job_id):
    """Undo `keep_previous` when nothing took the working file's place."""
    stem, ending = os.path.splitext(path)
    if not os.path.lexists(path):
        os.rename(f"{stem}-previous-{job_id}{ending}", path)


def copy_previous(path, job_id):
    """Copy a working file beside itself before a job changes it, once for each job."""
    stem, ending = os.path.splitext(checked(path))
    previous = f"{stem}-previous-{job_id}{ending}"
    if not os.path.lexists(previous):
        write_bytes(previous, read_bytes(path))


# How long an open window's last sign of life counts, in seconds: long
# enough for Designer to finish one slow step without looking closed.
OPEN_FOR = 120
# How often an open window gives one.
BEAT = 5
STILL_OPEN = ("This model is still open in another Designer window, so nothing was changed. Close it there "
              "first. If Designer stopped by itself, wait two minutes and try again.")


def open_path(work, asset):
    return os.path.join(work, asset + ".open.json")


def say_open(work, entry, job_id):
    """Note that this window has the model's working file open."""
    write_json(open_path(work, entry["asset"]), {"job": job_id, "at": time.time()})


def say_closed(work, entry, job_id):
    """Take this window's note away, never another window's."""
    path = open_path(work, entry["asset"])
    try:
        if read_note(path).get("job") == job_id:
            os.unlink(path)
    except OSError:
        pass


def open_elsewhere(work, entry, job_id):
    """Whether another Designer window has the model's working file open."""
    note = read_note(open_path(work, entry["asset"]))
    at = note.get("at")
    return (note.get("job") != job_id and type(at) in (int, float)
            and abs(time.time() - at) <= OPEN_FOR)


def digest(data):
    return hashlib.sha256(data).hexdigest()
