# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""Read Studio hand-offs and publish whole files, for the Marvelous Designer bridge.

Written from scratch by Cashel. It needs no Marvelous Designer, so the
tests run it on its own.
"""

import json
import math
import os
import re
import tempfile

PLUGIN = "cashel.marvelous-designer-bridge"
TOOLS = ("dress_in_marvelous", "drape_clothes", "set_fabric")
INVALID = "The model hand-off is incomplete. Start the tool again from Studio."
SETTING = "CASHEL_BRIDGE_JOB"


class Problem(Exception):
    """Only these plain, path-free messages may be shown to the person."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)


def job_folder(environ=None):
    """The job folder Studio names in CASHEL_BRIDGE_JOB.

    Marvelous Designer runs a script with no arguments of its own, so the
    setting Studio gives the program it starts is the only way in. A copy
    of Marvelous Designer the person started themselves has no job.
    """
    path = (os.environ if environ is None else environ).get(SETTING)
    require(isinstance(path, str) and path != "",
            "This Marvelous Designer wasn't opened by Cashel Studio. Close it, then choose "
            "Dress in Marvelous Designer on a character in Studio.")
    require(os.path.isabs(path) and os.path.isdir(path))
    folder = os.path.realpath(path)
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


def read_job(folder):
    """The job Studio wrote, checked, with its work folder."""
    job = read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024)
    require(type(job.get("layout")) is int and job["layout"] == 1 and job.get("plugin") == PLUGIN)
    require(job.get("job") == os.path.basename(folder) and job.get("tool") in TOOLS)
    require(job.get("way") == "open")
    require(plain(job.get("game")) and isinstance(job.get("arguments"), dict))
    entries = job.get("objects")
    require(isinstance(entries, list) and len(entries) == 1,
            "Choose exactly one character and start this tool again.")
    root = os.path.dirname(os.path.dirname(folder))
    work = checked(os.path.join(root, "work", PLUGIN, job["game"]))
    require(isinstance(job.get("work"), str) and os.path.isabs(job["work"]))
    require(os.path.realpath(job["work"]) == work and os.path.isdir(work))
    job["work"] = work
    require(os.path.isdir(checked(os.path.join(folder, "back"))))
    entry = entries[0]
    require(isinstance(entry, dict) and entry.get("kind") == "model",
            "Choose a character model. This bridge dresses models only.")
    asset = entry.get("asset")
    require(plain(asset))
    require(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I))
    require(entry.get("link") == job["game"] + "/" + asset)
    require(entry.get("file") == f"out/{asset}.glb", "Send the character as a GLB.")
    require(entry.get("back") == f"back/{asset}.glb")
    require(isinstance(entry.get("name"), str))
    require("content" not in entry or isinstance(entry["content"], str))
    require(os.path.isfile(checked(os.path.join(folder, entry["file"]))))
    return job


def write_bytes(path, data):
    """Replace path with data by rename, so a reader never sees half a file."""
    file = tempfile.NamedTemporaryFile("wb", dir=os.path.dirname(path), delete=False)
    try:
        with file:
            file.write(data)
        os.replace(file.name, checked(path))
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


def write_json(path, value):
    write_bytes(path, json.dumps(value).encode("utf-8"))


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and math.isfinite(value) and least <= value <= most,
            f"Choose a number between {least} and {most} for {key}.")
    return value


def choice(arguments, key, default, allowed):
    value = arguments.get(key, default)
    require(value in allowed, f"Choose one of {', '.join(allowed)} for {key}.")
    return value


def known(arguments, keys):
    """Refuse a setting the tool doesn't have, rather than quietly ignore it."""
    extra = sorted(set(arguments) - set(keys) - {"asset"})
    require(not extra, f"This tool has no setting called {extra[0][:40]}." if extra else INVALID)


def kept_content(work, asset):
    try:
        note = read_json(os.path.join(work, asset + ".studio.json"), 4096)
        return note.get("content")
    except (OSError, ValueError, Problem):
        return None
