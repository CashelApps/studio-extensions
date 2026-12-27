# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Open a Studio model in Maya's window, and send it back on every save.

Studio starts Maya with this script. The model is kept in one Maya file in
the game's work folder, under one linked group. Saving that file sends the
group back as the same model; a Save As to another name is a separate copy
and sends nothing. When Studio has a newer model than the kept file, the
file is set aside with -previous- in its name and a fresh one is made.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

TITLE = "Bridge for Maya"
SEPARATE = "This copy is separate. Save the original linked Maya file to update Studio."
NEWER = ("Another window saved this model since it was opened here, so this save was stopped to keep that work. Use "
         "Save As to keep this copy, or open the model again from Studio.")
FAILED = "Maya saved your work, but Studio couldn't receive the model. Check the linked group and save again."
# Kept for as long as Maya runs, so the callback isn't collected.
SESSION = {}


def tell(message, warning=False):
    """Say message in Maya's window, and in its script editor."""
    print(f"{TITLE}: {message}")
    try:
        import maya.api.OpenMaya as om
        import maya.cmds as cmds
        if warning:
            om.MGlobal.displayWarning(f"{TITLE}: {message}")
        cmds.inViewMessage(assistMessage=message, position="topCenter", fade=True, fadeStayTime=4000)
    except Exception:
        pass


def bring_in(folder, handoff, entry, path):
    """A fresh working file from the GLB, with any older one set aside."""
    import cashel_maya as maya
    import maya.cmds as cmds
    if os.path.lexists(path):
        previous = path[:-3] + "-previous-" + handoff["job"] + ".ma"
        job.require(os.path.isfile(path) and not os.path.lexists(previous))
        os.rename(path, previous)
        tell("Your earlier Maya file doesn't match the model Studio has now, so it is kept beside this one, "
             "with -previous- in its name.")
    pictures = job.checked(os.path.join(handoff["work"], "pictures", handoff["job"]))
    root = maya.from_glb(folder, entry, pictures)
    cmds.file(rename=path)
    cmds.file(save=True, type="mayaAscii", force=True)
    job.require(os.path.isfile(path) and os.path.realpath(cmds.file(query=True, sceneName=True)) == path)
    job.write_json(os.path.join(handoff["work"], entry["asset"] + ".studio.json"), {"content": entry.get("content")})
    return root


def may_save(path):
    """Before each save: False, which stops it, when the kept file is newer than this window's."""
    import maya.cmds as cmds
    try:
        name = cmds.file(query=True, sceneName=True) or ""
        if os.path.realpath(name) != path or not os.path.isfile(path):
            return True
        if os.path.getmtime(path) == SESSION.get("seen"):
            return True
    except Exception:
        return True
    tell(NEWER, warning=True)
    return False


def opened(path):
    """After any file opens: a kept file opened again here is this window's own."""
    import maya.cmds as cmds
    try:
        if os.path.realpath(cmds.file(query=True, sceneName=True) or "") == path:
            SESSION["seen"] = os.path.getmtime(path)
    except OSError:
        pass


def saved(folder, entry, path):
    """After each save: send the linked group back when the kept file changed."""
    import cashel_maya as maya
    import maya.cmds as cmds
    try:
        name = cmds.file(query=True, sceneName=True) or ""
        if os.path.realpath(name) != path:
            tell(SEPARATE, warning=True)
            return
        # An autosave goes to its own file and leaves this one alone.
        changed = SESSION["seen"] = os.path.getmtime(path)
        if changed == SESSION.get("sent"):
            return
        root = maya.find_root(entry)
        scene = maya.export(root, folder, entry)
        SESSION["sent"] = changed
        tell("Sent to Studio: " + maya.describe(scene) + ".")
    except job.Problem as problem:
        tell(str(problem), warning=True)
    except Exception:
        tell(FAILED, warning=True)
        import traceback
        traceback.print_exc()


def main():
    import maya.api.OpenMaya as om
    import maya.cmds as cmds
    folder = job.job_folder()
    handoff = job.read_job(folder, job.EDIT)
    job.new_enough(cmds.about(apiVersion=True))
    job.known(handoff["arguments"], ())
    entry = handoff["objects"][0]
    path = job.working_file(handoff["work"], entry["asset"])
    import cashel_maya as maya
    if job.still_ours(handoff["work"], entry):
        root = maya.from_file(path, entry)
    else:
        root = bring_in(folder, handoff, entry, path)
    SESSION["sent"] = SESSION["seen"] = os.path.getmtime(path)
    # Watch only after the first save, so opening the model sends nothing back.
    SESSION["callback"] = om.MSceneMessage.addCallback(
        om.MSceneMessage.kAfterSave, lambda *_: saved(folder, entry, path))
    SESSION["opened"] = om.MSceneMessage.addCallback(om.MSceneMessage.kAfterOpen, lambda *_: opened(path))
    SESSION["check"] = om.MSceneMessage.addCheckCallback(
        om.MSceneMessage.kBeforeSaveCheck, lambda *_: may_save(path))
    tell("Opened. Save this file to send the linked group back to Studio." + maya.lost(root))


def start():
    try:
        main()
    except job.Problem as problem:
        tell(str(problem), warning=True)
    except Exception:
        tell("Studio couldn't open this model in Maya. Check the GLB and your work folder.", warning=True)
        import traceback
        traceback.print_exc()


if __name__ == "__main__":
    try:
        import maya.utils
        # Maya runs the start-up command before its window is ready.
        maya.utils.executeDeferred(start)
    except ImportError:
        sys.exit(job.INVALID)
