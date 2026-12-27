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
    require(os.path.isfile(checked(path)))
    with open(path, "rb") as file:
        data = file.read(limit + 1)
    require(len(data) <= limit)
    value = json.loads(data)
    require(isinstance(value, dict))
    return value


def check_glb(path):
    """A portable GLB must not ask Blender to read other local files."""
    message = "Use a self-contained GLB with its buffers and textures embedded."
    require(os.path.isfile(checked(path)), message)
    require(os.path.getsize(path) <= 128 * 1024 * 1024, "Use a GLB up to 128 MiB.")
    with open(path, "rb") as file:
        header = file.read(20)
        require(len(header) == 20, message)
        magic, version, size, length, kind = struct.unpack("<4sIII4s", header)
        require(magic == b"glTF" and version == 2 and kind == b"JSON", message)
        require(size == os.fstat(file.fileno()).st_size, message)
        require(0 < length <= min(size - 20, 64 * 1024 * 1024), message)
        document = json.loads(file.read(length))
    require(isinstance(document, dict), message)

    def embedded(value):
        if isinstance(value, list):
            for item in value:
                embedded(item)
        elif isinstance(value, dict):
            for key, item in value.items():
                if key == "uri":
                    require(isinstance(item, str) and re.fullmatch(
                        r"data:(?:image/(?:png|jpeg|webp|ktx2)|application/(?:octet-stream|gltf-buffer))"
                        r";base64,[A-Za-z0-9+/]+={0,2}", item), message)
                else:
                    embedded(item)

    embedded(document)
    return document


def check_mesh_budget(meshes, target_faces=0):
    """Count instances individually before expanding shared geometry."""
    require(len(meshes) <= 1024 and sum(len(m.data.vertices) for m in meshes) <= 2_000_000
            and sum(len(m.data.loops) for m in meshes) <= 6_000_000,
            "Split this model into smaller groups of meshes, counting every instance.")
    require(target_faces * len(meshes) <= 1_000_000,
            "Reduce the total target to at most one million faces per model.")


def read_job(folder, tools):
    job = read_json(os.path.join(folder, "job.json"), 2 * 1024 * 1024)
    require(type(job.get("layout")) is int and job["layout"] == 1 and job.get("plugin") == PLUGIN)
    tool = job.get("tool")
    allowed = (tools,) if isinstance(tools, str) else tools
    require(job.get("job") == os.path.basename(folder) and tool in allowed)
    require(job.get("way") == ("open" if tool == "edit_in_blender" else "job"))
    require(plain(job.get("game")) and isinstance(job.get("arguments"), dict))
    entries = job.get("objects")
    if tool in ("edit_in_blender", "blender_operators"):
        require(isinstance(entries, list) and len(entries) == 1, "Choose exactly one model.")
    else:
        require(isinstance(entries, list) and 1 <= len(entries) <= 16,
                "Choose one to sixteen models at a time.")
    root = os.path.dirname(os.path.dirname(folder))
    work = checked(os.path.join(root, "work", PLUGIN, job["game"]))
    require(isinstance(job.get("work"), str) and os.path.isabs(job["work"]))
    require(os.path.realpath(job["work"]) == work and os.path.isdir(work))
    job["work"] = work
    require(os.path.isdir(checked(os.path.join(folder, "back"))))
    seen = set()
    for entry in entries:
        check_entry(folder, job["game"], entry)
        asset = entry["asset"].casefold()
        require(asset not in seen, "Give each model a distinct ID, even ignoring case.")
        seen.add(asset)
    return job


def check_entry(folder, game, entry):
    require(isinstance(entry, dict) and entry.get("kind") == "model")
    asset = entry.get("asset")
    require(plain(asset))
    require(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I))
    require(entry.get("link") == game + "/" + asset)
    require(entry.get("file") == f"out/{asset}.glb")
    require(entry.get("back") == f"back/{asset}.glb")
    require(isinstance(entry.get("name"), str))
    require("content" not in entry or isinstance(entry["content"], str))
    check_glb(os.path.join(folder, entry["file"]))


def write_json(path, value):
    file = tempfile.NamedTemporaryFile("w", dir=os.path.dirname(path), delete=False, encoding="utf-8")
    try:
        with file:
            json.dump(value, file)
        os.replace(file.name, checked(path))
    finally:
        if os.path.exists(file.name):
            os.unlink(file.name)


def batch_summary(results):
    """Keep the last model's result visible within Studio's 2,000 characters."""
    full = " ".join(f"{asset}: {answer}" for asset, answer in results)
    if len(full) <= 2000:
        return full
    # An approved operator returns one identical message for every model.
    if all(answer == results[0][1] for _, answer in results):
        return f"{results[0][1]} Models: " + ", ".join(asset for asset, _ in results)
    return "In input order: " + " ".join(
        f"{i}. {answer}" for i, (_, answer) in enumerate(results, start=1)
    )


def say(folder, says=None, problem=None):
    """Keep local paths, filenames from exceptions and tracebacks out of Studio."""
    write_json(os.path.join(folder, "said.json"), {"problem": problem} if problem else {"says": says})


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and least <= value <= most and math.isfinite(value),
            f"Choose a number between {least} and {most} for {key}.")
    return float(value)


def integer(arguments, key, default, least, most):
    value = number(arguments, key, default, least, most)
    require(value.is_integer(), f"Choose a whole number for {key}.")
    return int(value)


def kept_content(work, asset):
    try:
        note = read_json(os.path.join(work, asset + ".studio.json"), 4096)
        return note.get("content")
    except (OSError, ValueError, Problem):
        return None


def finished(result, reason):
    require("FINISHED" in result, reason)


def import_glb(bpy, path):
    """Bring in a checked GLB and return its new objects, with each clip's notes on its action.

    Blender reads the notes on objects and materials itself, but not those on
    clips, such as a clip's named moments.
    """
    document = check_glb(path)
    before = set(bpy.data.objects)
    finished(bpy.ops.import_scene.gltf(filepath=path), "Blender could not import the GLB.")
    objects = set(bpy.data.objects) - before
    notes = {clip["name"]: clip["extras"] for clip in document.get("animations", [])
             if isinstance(clip.get("name"), str) and isinstance(clip.get("extras"), dict)}
    if notes:
        for item in objects:
            for owner in (item, item.data, getattr(item.data, "shape_keys", None)):
                for track in getattr(getattr(owner, "animation_data", None), "nla_tracks", ()):
                    for strip in track.strips:
                        for key, value in notes.get(track.name, {}).items():
                            try:
                                strip.action[key] = value
                            except (TypeError, ValueError, AttributeError):
                                pass  # Blender has no place for this value.
    return objects


def has_shapes(items):
    return any(item.type == "MESH" and item.data.shape_keys is not None for item in items)


def export_glb(bpy, folder, entry, verify=None, **options):
    """Publish only a complete export. A cancelled operator can return normally."""
    with tempfile.NamedTemporaryFile(dir=folder, suffix=".glb", delete=False) as file:
        path = file.name
    try:
        # Blender keeps the notes a game puts on objects, materials and clips,
        # such as a clip's named moments, as custom properties. They go back too.
        finished(bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", check_existing=False, export_extras=True, **options,
        ), "Blender cancelled the GLB export.")
        document = check_glb(path)
        if verify:
            verify(document)
        os.replace(path, checked(os.path.join(folder, entry["back"])))
    finally:
        if os.path.exists(path):
            os.unlink(path)
