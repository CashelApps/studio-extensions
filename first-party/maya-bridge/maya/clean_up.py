# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Clean up a model in Maya without its window, and send it back.

Welds points closer than the weld distance with Maya's Merge Vertices,
prunes skin weights too small to see, deletes empty groups, then drops
triangles with no area and points no triangle uses. A model that needs
none of it is left as it is.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

TOOL = "clean_up_model"
# How many of the groups it deleted the answer names.
MOST_NAMED = 6


def tidy(scene):
    """Drop triangles with no area and unused points. Returns how many triangles went."""
    dropped = 0
    for mesh in scene["meshes"]:
        for prim in mesh["primitives"]:
            positions = prim["positions"]
            kept = []
            indices = prim["indices"]
            for k in range(0, len(indices) - 2, 3):
                a, b, c = (positions[i] for i in indices[k:k + 3])
                ab = [b[n] - a[n] for n in range(3)]
                ac = [c[n] - a[n] for n in range(3)]
                cross = (ab[1] * ac[2] - ab[2] * ac[1], ab[2] * ac[0] - ab[0] * ac[2], ab[0] * ac[1] - ab[1] * ac[0])
                if sum(x * x for x in cross) <= 1e-24 or len(set(indices[k:k + 3])) < 3:
                    dropped += 1
                    continue
                kept.extend(indices[k:k + 3])
            used = sorted(set(kept))
            new = {old: n for n, old in enumerate(used)}
            for key in ("positions", "normals", "uvs", "colors", "joints", "weights"):
                if prim.get(key) is not None:
                    prim[key] = [prim[key][i] for i in used]
            prim["indices"] = [new[i] for i in kept]
        mesh["primitives"] = [p for p in mesh["primitives"] if p["indices"]]
    return dropped


def empty_groups(root, maya):
    """Delete groups under root that hold nothing and move no bone or mesh. Returns their names.

    One under a bone stays, since games hang a sword or a hat on those.
    """
    import maya.cmds as cmds
    removed = []
    bones = set()
    for cluster in cmds.ls(type="skinCluster") or []:
        bones.update(cmds.ls(cmds.skinCluster(cluster, query=True, influence=True) or [], long=True))
    while True:
        gone = [node for node in maya.tree(root)
                if cmds.nodeType(node) == "transform" and node not in bones
                and not any(node.startswith(bone + "|") for bone in bones)
                and not cmds.listRelatives(node, children=True, fullPath=True)
                and not maya.animated(node, sum(maya.ATTRS.values(), ()), -1e9, 1e9)]
        if not gone:
            return removed
        removed += [maya.exported_name(node) for node in gone]
        cmds.delete(gone)


def work(folder, handoff, entry):
    import cashel_maya as maya
    import maya.cmds as cmds
    arguments = handoff["arguments"]
    job.known(arguments, ("weld", "prune"))
    weld = job.number(arguments, "weld", 0.0001, 0, 0.1)
    prune = job.number(arguments, "prune", 0.01, 0, 0.2)
    root = maya.from_glb(folder, entry, os.path.join(folder, "pictures"))
    before = maya.read(root)
    if weld > 0:
        for shape in cmds.ls(cmds.listRelatives(root, allDescendents=True, fullPath=True) or [],
                             type="mesh", long=True) or []:
            if maya.skin_of(shape):
                continue
            cmds.polyMergeVertex(shape, distance=weld * maya.CM, alwaysMergeTwoVertices=False,
                                 constructionHistory=False)
    if prune > 0:
        for cluster in cmds.ls(type="skinCluster") or []:
            for shape in cmds.skinCluster(cluster, query=True, geometry=True) or []:
                cmds.skinPercent(cluster, shape, pruneWeights=prune, normalize=True)
    removed = empty_groups(root, maya)

    def change(scene):
        tidy(scene)
        # The writer gives the same bytes for the same model, so this says
        # whether anything at all changed, pruned weights included.
        return maya.glb.write(scene) != maya.glb.write(before)

    scene = maya.export(root, folder, entry, change)
    if not os.path.exists(os.path.join(folder, entry["back"])):
        return "Nothing to clean up: the model was left as it was."
    parts = [f"{maya.glb.triangles(before):,} to {maya.glb.triangles(scene):,} triangles",
             f"{maya.glb.vertices(before):,} to {maya.glb.vertices(scene):,} points"]
    if removed:
        named = ", ".join(f'"{job.short(name)}"' for name in removed[:MOST_NAMED])
        more = f" and {len(removed) - MOST_NAMED} more" if len(removed) > MOST_NAMED else ""
        parts.append(f"{len(removed)} empty group{'s' if len(removed) != 1 else ''} removed ({named}{more})")
    if prune > 0 and scene["skins"]:
        parts.append(f"skin weights under {prune:g} pruned")
    return "Maya cleaned up the model: " + ", ".join(parts) + "." + maya.lost(root)


if __name__ == "__main__":
    job.hidden(TOOL, work)
