# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Bake a model's animation to plain keys in Maya, and send it back.

When the kept Maya file is still of the model Studio has, the bake starts
from it, so IK, constraints and expressions in the person's rig are baked
into keys on the bones. Otherwise it starts from the GLB. The rest pose
and every clip are baked in one pass with Maya's Bake Simulation, an Euler filter
smooths the turns, and the frame rate can change on the way.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

TOOL = "bake_animation"
RATES = (15, 24, 25, 30, 48, 50, 60)


def rescale(root, maya, old, new):
    """Move each clip's frames to the new rate, as Maya moved the keys."""
    import maya.cmds as cmds
    clips = maya.clips_of(root)
    for clip in clips:
        clip["start"] = int(round(clip["start"] * new / old))
        clip["end"] = int(round(clip["end"] * new / old))
    if maya.read_text(root, maya.BOOKMARKS) == "1":
        for mark in cmds.ls(type="timeSliderBookmark") or []:
            for attr in ("timeRangeStart", "timeRangeStop"):
                cmds.setAttr(f"{mark}.{attr}", round(cmds.getAttr(f"{mark}.{attr}") * new / old))
    maya.text_attr(root, maya.CLIPS, maya.json.dumps(clips))
    rest = maya.rest_of(root)
    if rest is not None:
        maya.text_attr(root, maya.REST, str(int(round(rest * new / old))))


def bakeable(root, maya):
    """The bones and groups under root, but not a skinned mesh, which only its bones move."""
    out = []
    for node in maya.tree(root):
        shapes = maya.meshes_under(node)
        if shapes and any(maya.skin_of(s) for s in shapes):
            continue
        out.append(node)
    return out


def still(scene):
    """Drop channels that hold the rest pose all through a clip, and clips left empty.

    Bake Simulation keys every attribute of every node it bakes, so a bone
    the clip never moves would otherwise come back with keys of its own.
    """
    import cashel_maths as maths
    for animation in scene["animations"]:
        kept = []
        for channel in animation["channels"]:
            node = scene["nodes"][channel["node"]]
            rest = {"translation": node["t"], "rotation": node["r"], "scale": node["s"]}[channel["path"]]
            if channel["path"] == "rotation":
                same = all(maths.same_turn(v, rest, 1e-9) for v in channel["values"])
            else:
                same = all(maths.close(v, rest, 1e-6) for v in channel["values"])
            if not same:
                kept.append(channel)
        animation["channels"] = kept
    scene["animations"] = [a for a in scene["animations"] if a["channels"]]


def work(folder, handoff, entry):
    import cashel_maya as maya
    import maya.cmds as cmds
    arguments = handoff["arguments"]
    job.known(arguments, ("fps",))
    rate = arguments.get("fps")
    job.require(rate is None or (type(rate) is int and rate in RATES),
                "Choose fps from " + ", ".join(str(r) for r in RATES) + ".")
    path = job.working_file(handoff["work"], entry["asset"])
    rigged = job.still_ours(handoff["work"], entry)
    if rigged:
        root = maya.from_file(path, entry)
    else:
        root = maya.from_glb(folder, entry, os.path.join(folder, "pictures"))
    maya.prepare()
    old = maya.fps()
    if rate is not None and rate != old:
        cmds.currentUnit(time=maya.unit_for(rate), updateAnimation=True)
        rescale(root, maya, old, rate)
    clips = maya.clips_of(root)
    if not clips:
        start = int(cmds.playbackOptions(query=True, minTime=True))
        end = int(cmds.playbackOptions(query=True, maxTime=True))
        clips = [{"name": "Take", "start": start, "end": end}]
    for clip in clips:
        job.require(clip["end"] >= clip["start"], "Give each clip's bookmark an end after its start, then try again.")
    nodes = bakeable(root, maya)
    job.require(nodes, "There was no animation to bake. Nothing was changed.")
    attrs = list(sum(maya.ATTRS.values(), ()))
    # One bake over the rest pose and every clip: baking turns the rig's
    # control off, so a second bake would sample the bones without it.
    rest = maya.rest_of(root)
    start = min([c["start"] for c in clips] + ([rest] if rest is not None else []))
    end = max(c["end"] for c in clips)
    job.require(end - start <= 2 * maya.glb.MOST_SECONDS * maya.fps(), maya.glb.TOO_LONG)
    cmds.bakeResults(nodes, simulation=True, time=(start, end), sampleBy=1, disableImplicitControl=True,
                     preserveOutsideKeys=True, sparseAnimCurveBake=False, minimizeRotation=True, attribute=attrs)
    found = cmds.listRelatives(root, allDescendents=True, fullPath=True) or []
    constraints = cmds.ls(found, type="constraint", long=True) or []
    if constraints:
        cmds.delete(constraints)
    curves = cmds.listConnections(nodes, type="animCurveTA", source=True, destination=False) or []
    if curves:
        cmds.filterCurve(curves, filter="euler")

    def animated(result):
        still(result)
        job.require(result["animations"], "There was no animation to bake. Nothing was changed.")
    scene = maya.export(root, folder, entry, animated)
    names = ", ".join(job.short(a["name"]) for a in scene["animations"][:5])
    more = len(scene["animations"]) - 5
    keys = sum(len(c["times"]) for a in scene["animations"] for c in a["channels"])
    count = len(scene["animations"])
    source = "your Maya file's rig" if rigged else "the model in Studio"
    return (f"Baked {count} clip{'s' if count != 1 else ''} ({names}{f' and {more} more' if more > 0 else ''}) "
            f"from {source} at {maya.fps():g} frames a second: {keys:,} keys after thinning{maya.outside(scene)}." + maya.lost(root))


if __name__ == "__main__":
    job.hidden(TOOL, work)
