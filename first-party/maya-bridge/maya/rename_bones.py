# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Rename a character's bones to Cashel's standard skeleton in Maya.

The bones are matched by cashel_bones, or by the names the person gives,
renamed in Maya without its window, and the model is sent back with every
clip kept. With check on, nothing changes and Studio is told the matches.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_bones as bones  # noqa: E402
import cashel_job as job  # noqa: E402

TOOL = "rename_bones"
SHOWN = 6


def moving(scene):
    """The bones that move at least one point."""
    out = set()
    for node in scene["nodes"]:
        if node["mesh"] is None or node["skin"] is None:
            continue
        joints = scene["skins"][node["skin"]]["joints"]
        for prim in scene["meshes"][node["mesh"]]["primitives"]:
            for js, ws in zip(prim.get("joints") or [], prim.get("weights") or []):
                out.update(joints[j] for j, w in zip(js, ws) if w > 0 and j < len(joints))
    return out


def listed(pairs):
    shown = [f"{job.short(old)} to {job.short(new)}" for old, new in pairs[:SHOWN]]
    more = len(pairs) - SHOWN
    return "; ".join(shown) + (f"; and {more} more" if more > 0 else "")


def work(folder, handoff, entry):
    import cashel_maya as maya
    import maya.cmds as cmds
    arguments = handoff["arguments"]
    job.known(arguments, ("names", "check"))
    check = arguments.get("check", False)
    job.require(type(check) is bool, "Set check to true or false.")
    root = maya.from_glb(folder, entry, os.path.join(folder, "pictures"))
    scene = maya.read(root)
    if "names" in arguments:
        mapping = bones.given(scene, arguments["names"])
    else:
        mapping = bones.match(scene, moving(scene))
    pairs = [(scene["nodes"][n]["name"], new) for n, new in sorted(mapping.items())
             if scene["nodes"][n]["name"] != new]
    if not pairs:
        return bones.UNCHANGED
    if check:
        return f"Would rename {len(pairs)} bones: {listed(pairs)}. Nothing was changed."
    nodes = [n for n in maya.tree(root) if not maya.shape_holder(n)]
    taken = set(mapping.values())
    # Deepest first, so renaming a bone never changes the path of one still to do.
    for n in sorted(range(len(nodes)), key=lambda n: -nodes[n].count("|")):
        node = nodes[n]
        old = scene["nodes"][n]["name"]
        if n in mapping:
            new = mapping[n]
        elif old in taken:
            new = old + "_old"
        else:
            continue
        if new == old:
            continue
        renamed = cmds.ls(cmds.rename(node, maya.safe(new, "bone")), long=True)[0]
        maya.text_attr(renamed, maya.NAME, new)
        maya.text_attr(renamed, maya.MAYA_NAME, renamed.rsplit("|", 1)[-1])

    def kept_names(result):
        job.require(taken <= {node["name"] for node in result["nodes"]},
                    "Maya didn't keep every new bone name. Nothing was changed.")
    result = maya.export(root, folder, entry, kept_names)
    clips = len(result["animations"])
    kept = f", with its {clips} clip{'s' if clips != 1 else ''} kept" if clips else ""
    return f"Renamed {len(pairs)} bones to Cashel's skeleton{kept}: {listed(pairs)}." + maya.lost(root)


if __name__ == "__main__":
    job.hidden(TOOL, work)
