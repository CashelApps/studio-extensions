# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""Set a material's sliders in Designer and bring the model back with its maps.

A hidden job: Designer opens the model's material package (a plain one
the first time), sets the inputs the assistant gave, computes the maps,
puts them on the model, saves the package and closes. A copy of the package
from before the change stays beside it. While it runs, the material is
noted as open, so no window opens it, and a package that changed all the
same is never written over.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_designer as designing  # noqa: E402
import cashel_job as job  # noqa: E402

TOOL = "render_material"
FAILED = "Designer could not render this material. Check the GLB and your local work folder."
CHANGED = ("This model's material was saved in Designer while its maps were being made, so nothing was changed. "
           "Close it there and try again.")


def stamp(path):
    """The package on the disk as it is now."""
    info = os.stat(path)
    return info.st_mtime_ns, info.st_size


def unmake(path, loaded, handoff):
    """Take the plain package away again when the job that made it changed nothing."""
    try:
        if not job.open_elsewhere(handoff["work"], handoff["objects"][0], handoff["job"]) and stamp(path) == loaded:
            os.unlink(path)
    except OSError:
        pass


def run(app, folder):
    handoff = job.read_job(folder, TOOL)
    arguments = handoff["arguments"]
    entry = handoff["objects"][0]
    known = {"asset", "inputs", "size", "material", "normal_format"}
    job.require(set(arguments) <= known, f"Give only: {', '.join(sorted(known))}.")
    size = job.choice(arguments, "size", 1024, designing.SIZES)
    directx = job.choice(arguments, "normal_format", "directx", ("directx", "opengl")) == "directx"
    wanted = job.words(arguments, "material", 64)
    inputs = arguments.get("inputs", {})
    path = job.checked(os.path.join(handoff["work"], entry["asset"] + ".sbs"))
    # The person may have this material open: their next save would undo this change.
    job.require(not job.open_elsewhere(handoff["work"], entry, handoff["job"]), job.STILL_OPEN)
    job.say_open(handoff["work"], entry, handoff["job"])
    run.closed = lambda: job.say_closed(handoff["work"], entry, handoff["job"])
    made = not os.path.isfile(path)
    package = designing.starter(app, path) if made else designing.load(app, path)
    run.package = package
    loaded = stamp(path)
    if made:
        run.unmake = lambda: unmake(path, loaded, handoff)
    graph = designing.graph_of(package, wanted)
    changed = designing.set_inputs(graph, inputs)
    designing.set_size(graph, size)

    def ready():
        # One map can take so long that this job looks stopped, and the
        # person opens the material: what they saved then stays.
        job.require(not job.open_elsewhere(handoff["work"], entry, handoff["job"]), job.STILL_OPEN)
        job.require(stamp(path) == loaded, CHANGED)
        if not made:
            job.copy_previous(path, handoff["job"])
    count = designing.bring_back(graph, folder, entry, directx, ready,
                                 lambda: designing.still_open(handoff["work"], entry, handoff["job"]))
    app.getPackageMgr().savePackage(package)
    run.unmake = None
    says = (f"Rendered {job.name_of(entry)} at {size} pixels with {changed} input"
            f"{'s' if changed != 1 else ''} changed, on {count} part{'s' if count != 1 else ''}.")
    if made:
        says += " It had no Designer material, so it got a plain one; open it in Designer to build it."
    else:
        says += " The material from before is kept beside it, with -previous- in its name."
    return says


def main():
    app, folder = None, None
    run.package = None
    run.closed = None
    run.unmake = None
    try:
        folder = job.hidden_folder()
        app = designing.designer()
        job.say(folder, says=run(app, folder))
    except Exception as error:
        if run.unmake is not None:
            run.unmake()
        if folder is not None:
            try:
                job.say(folder, problem=designing.shown(error, FAILED))
            except Exception:
                pass
    finally:
        if run.closed is not None:
            run.closed()
        # Run by hand, or in the window Studio opened to work in, this is the
        # person's own Designer.
        if folder is not None:
            designing.quit_designer(app, run.package)


designing.later(0, main)
