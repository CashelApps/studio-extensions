# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Read Studio hand-offs and publish complete GLBs in the assigned folder."""

import json
import math
import os
import re
import struct
import sys
import tempfile

PLUGIN = "cashel.blender-bridge"
INVALID = "The model hand-off is incomplete. Start the tool again from Studio."


class Problem(Exception):
    """Only these plain, path-free messages may be shown in Studio."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)


def job_folder():
    argv = sys.argv
    rest = argv[argv.index("--") + 1:] if "--" in argv else []
    env = os.environ.get("CASHEL_BRIDGE_JOB")
    path = rest[0] if rest else env
    require(path and os.path.isabs(path) and os.path.isdir(path))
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


def check_glb(path):
    """A portable GLB must not ask Blender to read other local files."""
    message = "Use a self-contained GLB with its buffers and textures embedded."
    with open(checked(path), "rb") as file:
        header = file.read(20)
        require(len(header) == 20, message)
        magic, version, size, length, kind = struct.unpack("<4sIII4s", header)
        require(magic == b"glTF" and version == 2 and kind == b"JSON", message)
        require(size == os.fstat(file.fileno()).st_size, message)
        require(0 < length <= min(size - 20, 64 * 1024 * 1024), message)
        document = json.loads(file.read(length))
    require(isinstance(document, dict), message)
    for group in ("buffers", "images"):
        resources = document.get(group, [])
        require(isinstance(resources, list), message)
        for resource in resources:
            require(isinstance(resource, dict), message)
            if "uri" in resource:
                uri = resource["uri"]
                require(isinstance(uri, str) and uri.startswith("data:") and ";base64," in uri, message)


def read_job(folder, tool):
    job = read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024)
    require(type(job.get("layout")) is int and job["layout"] == 1 and job.get("plugin") == PLUGIN)
    require(job.get("job") == os.path.basename(folder) and job.get("tool") == tool)
    require(job.get("way") == ("open" if tool == "edit_in_blender" else "job"))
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
    require("content" not in entry or isinstance(entry["content"], str))
    check_glb(os.path.join(folder, entry["file"]))
    return job


def write_json(path, value):
    file = tempfile.NamedTemporaryFile("w", dir=os.path.dirname(path), delete=False, encoding="utf-8")
    try:
        with file:
            json.dump(value, file)
        os.replace(file.name, checked(path))
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


def say(folder, says=None, problem=None):
    """Keep local paths, filenames from exceptions and tracebacks out of Studio."""
    write_json(os.path.join(folder, "said.json"), {"problem": problem} if problem else {"says": says})


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and least <= value <= most and math.isfinite(value),
            f"Choose a number between {least} and {most} for {key}.")
    return float(value)


def kept_content(work, asset):
    try:
        note = read_json(os.path.join(work, asset + ".studio.json"), 4096)
        return note.get("content")
    except (OSError, ValueError, Problem):
        return None


def finished(result, reason):
    require("FINISHED" in result, reason)


def has_shapes(items):
    return any(item.type == "MESH" and item.data.shape_keys is not None for item in items)


def export_glb(bpy, folder, entry, **options):
    """Publish only a complete export. A cancelled operator can return normally."""
    with tempfile.NamedTemporaryFile(dir=folder, suffix=".glb", delete=False) as file:
        path = file.name
    try:
        finished(bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", check_existing=False, **options,
        ), "Blender cancelled the GLB export.")
        check_glb(path)
        os.replace(path, checked(os.path.join(folder, entry["back"])))
    finally:
        if os.path.exists(path):
            os.unlink(path)
