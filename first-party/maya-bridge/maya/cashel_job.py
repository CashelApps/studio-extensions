# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Read Studio hand-offs, say what happened and publish whole GLBs.

Written from scratch by Cashel. It needs no Maya, so the hidden jobs and
the open session share it, and the tests run it on its own.
"""

import json
import math
import os
import re
import sys
import tempfile

PLUGIN = "cashel.maya-bridge"
EDIT = "edit_in_maya"
INVALID = "The model hand-off is incomplete. Start the tool again from Studio."
# Maya 2024 is the first with the Python 3.10 these scripts are written for.
OLDEST = 20240000
OLDEST_WORDS = "This bridge needs Maya 2024 or newer."


class Problem(Exception):
    """Only these plain, path-free messages may be shown in Studio."""


def require(condition, message=INVALID):
    if not condition:
        raise Problem(message)


def job_folder(given=None):
    """The job folder: the one Studio names in CASHEL_BRIDGE_JOB.

    mayapy is also handed it as its one argument, and the two must agree.
    The open session reads only the setting, since Maya's own command line
    would paste a path into code.
    """
    env = os.environ.get("CASHEL_BRIDGE_JOB")
    path = given or env
    require(isinstance(path, str) and os.path.isabs(path) and os.path.isdir(path))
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


def read_job(folder, tool):
    """The job Studio wrote for tool, checked, with its work folder made."""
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
    require(isinstance(entry, dict) and entry.get("kind") == "model",
            "Choose a model. This bridge works on models only.")
    asset = entry.get("asset")
    require(plain(asset))
    require(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I))
    require(entry.get("link") == job["game"] + "/" + asset)
    require(entry.get("file") == f"out/{asset}.glb",
            "Send the model as a GLB. A MagicaVoxel model needs the MagicaVoxel bridge.")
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


def say(folder, says=None, problem=None):
    """Keep local paths, filenames from exceptions and tracebacks out of Studio."""
    write_json(os.path.join(folder, "said.json"), {"problem": problem} if problem else {"says": says})


def number(arguments, key, default, least, most):
    value = arguments.get(key, default)
    require(type(value) in (float, int) and math.isfinite(value) and least <= value <= most,
            f"Choose a number between {least} and {most} for {key}.")
    return float(value)


def choice(arguments, key, default, allowed):
    value = arguments.get(key, default)
    require(value in allowed, f"Choose one of {', '.join(allowed)} for {key}.")
    return value


def known(arguments, keys):
    """Refuse a setting the tool doesn't have, rather than quietly ignore it."""
    extra = sorted(set(arguments) - set(keys) - {"asset"})
    require(not extra, f"This tool has no setting called {extra[0][:40]}." if extra else INVALID)


def note_of(work, asset):
    """What the kept file was made from ("content"), and what Bring back sent of it ("sent")."""
    try:
        return read_json(os.path.join(work, asset + ".studio.json"), 4096)
    except (OSError, ValueError, Problem):
        return {}


def working_file(work, asset):
    return checked(os.path.join(work, asset + ".ma"))


def still_ours(work, entry):
    """Whether the Maya file in the work folder is of the model Studio has now."""
    note = note_of(work, entry["asset"])
    return (os.path.isfile(working_file(work, entry["asset"])) and bool(entry.get("content"))
            and entry["content"] in (note.get("content"), note.get("sent")))


def ours(path):
    """Whether path, made canonical, is in this job's folder or the bridge's own work folder."""
    try:
        folder = job_folder()
    except Problem:
        return False
    work = os.path.join(os.path.dirname(os.path.dirname(folder)), "work", PLUGIN)
    return any(os.path.normcase(path).startswith(os.path.normcase(root) + os.sep) for root in (folder, work))


def short(name, most=40):
    """A name out of a model, cut short and on one line, for a message."""
    name = "".join(c if c.isprintable() else " " for c in name)
    return name if len(name) <= most else name[:most] + "..."


def new_enough(version):
    require(type(version) is int and version >= OLDEST, OLDEST_WORDS)


def hidden(tool, work):
    """Run a hidden job in mayapy: Maya without its window.

    work(folder, job, entry) does the job and returns the line Studio shows.
    Whatever happens, said.json says it in plain words, and Maya is shut
    down cleanly so mayapy ends.
    """
    sys.dont_write_bytecode = True
    folder = None
    started = False
    try:
        folder = job_folder(sys.argv[1] if len(sys.argv) > 1 else None)
        handoff = read_job(folder, tool)
        import maya.standalone
        maya.standalone.initialize(name="python")
        started = True
        import maya.cmds as cmds
        new_enough(cmds.about(apiVersion=True))
        say(folder, says=work(folder, handoff, handoff["objects"][0]))
    except Problem as problem:
        if folder is None:
            sys.exit(str(problem))
        say(folder, problem=str(problem))
    except Exception:
        if folder is None:
            sys.exit(INVALID)
        say(folder, problem="Maya stopped while doing this job, so nothing was changed. "
                            "Check the model opens in Maya, then try again.")
        import traceback
        traceback.print_exc()
    finally:
        if started:
            try:
                import maya.standalone
                maya.standalone.uninitialize()
            except Exception:
                pass
