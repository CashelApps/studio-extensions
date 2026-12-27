# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Build a model in a Maya scene, and read one back, from a plain description.

The description is the one cashel_glb reads from and writes to a GLB. Each
model lives under one linked group, a transform marked with the Studio
link, so a save sends back only what is inside it. Written from scratch
against Maya's public Python commands and its Python API 2.0.

Maya works in centimetres and glTF in metres, so every length is scaled by
100 on the way in and back on the way out. Rotations are kept in Maya's
default xyz order. glTF has no scale compensation on bones, so joints made
here have it off.
"""

import json
import os
import re

from cashel_job import Problem, ours, require, short
import cashel_glb as glb
import cashel_maths as maths

import maya.cmds as cmds
import maya.api.OpenMaya as om
import maya.api.OpenMayaAnim as oma

CM = 100.0
LINK = "cashel_link"
ASSET = "cashel_asset"
CONTENT = "cashel_content"
CLIPS = "cashel_clips"
REST = "cashel_rest"
BOOKMARKS = "cashel_bookmarks"
NAME = "cashel_name"
MAYA_NAME = "cashel_maya_name"
EXTRAS = "cashel_extras"
SHAPE_OF = "cashel_shape_of"
MATERIAL = "cashel_gltf"
SAMPLER = "cashel_sampler"
OCCLUSION = "cashel_occlusion"
CLIP_NOTES = "cashel_clip_notes"
LOST = "cashel_lost"
# The frame of the rest pose. Clips start after it with a gap between each.
REST_FRAME = 0
GAP = 10
RATES = {"game": 15, "film": 24, "pal": 25, "ntsc": 30, "show": 48, "palf": 50, "ntscf": 60}
ATTRS = {"translation": ("tx", "ty", "tz"), "rotation": ("rx", "ry", "rz"), "scale": ("sx", "sy", "sz")}
NODES = ("transform", "joint")
MOST_PICTURE = 64 * 1024 * 1024
SIDE = "Keep every part of the model, and every bone it is skinned to, inside its linked group."


def prepare():
    """Lengths in centimetres and angles in degrees, whatever the file had."""
    cmds.currentUnit(linear="cm", angle="deg")


def fps():
    unit = cmds.currentUnit(query=True, time=True)
    if unit in RATES:
        return RATES[unit]
    found = re.fullmatch(r"(\d+(?:\.\d+)?)fps", unit or "")
    require(found, "Set Maya's frame rate to a number of frames a second, then save again.")
    return float(found.group(1))


def unit_for(rate):
    for unit, value in RATES.items():
        if value == rate:
            return unit
    return f"{int(rate)}fps"


def rate_for(scene):
    """The frame rate the clips' key times fall on, or 30."""
    times = [t for a in scene["animations"] for c in a["channels"] for t in c["times"]]
    for rate in (30, 24, 60, 25, 50, 15):
        if all(abs(t * rate - round(t * rate)) < 1e-3 for t in times):
            return rate
    return 30


def safe(name, fallback):
    name = re.sub(r"[^A-Za-z0-9_]", "_", name or "")[:60] or fallback
    return "n_" + name if name[0].isdigit() else name


def text_attr(node, attr, value):
    if not cmds.attributeQuery(attr, node=node, exists=True):
        cmds.addAttr(node, longName=attr, dataType="string")
    cmds.setAttr(f"{node}.{attr}", value, type="string")


def read_text(node, attr):
    if cmds.attributeQuery(attr, node=node, exists=True):
        value = cmds.getAttr(f"{node}.{attr}")
        return value if isinstance(value, str) else None
    return None


def read_note(node, attr):
    try:
        return json.loads(read_text(node, attr) or "null")
    except ValueError:
        return None


def object_of(name):
    selection = om.MSelectionList()
    selection.add(name)
    return selection.getDependNode(0)


def path_of(name):
    selection = om.MSelectionList()
    selection.add(name)
    return selection.getDagPath(0)


def set_local(node, t, r, s):
    cmds.setAttr(f"{node}.translate", t[0] * CM, t[1] * CM, t[2] * CM, type="double3")
    cmds.setAttr(f"{node}.rotate", *maths.euler_of(r), type="double3")
    cmds.setAttr(f"{node}.scale", *s, type="double3")


def scaled(matrix, factor):
    out = list(matrix)
    for i in (12, 13, 14):
        out[i] *= factor
    return out


def linked_roots(link):
    return [node for node in cmds.ls(type="transform", long=True) or []
            if read_text(node, LINK) == link]


def find_root(entry):
    """The one linked group of entry. A copy or a missing one exports nothing."""
    found = linked_roots(entry["link"])
    require(len(found) == 1 and read_text(found[0], ASSET) == entry["asset"],
            "Keep exactly one linked group for this model: the one the bridge made.")
    return found[0]


# Building ------------------------------------------------------------------

def build(scene, entry, pictures):
    """Make the model under a new linked group and return the group.

    pictures is a folder the model's textures are written to, since Maya
    reads a texture from a file.
    """
    prepare()
    rate = rate_for(scene)
    cmds.currentUnit(time=unit_for(rate))
    root = cmds.createNode("transform", name=safe(entry.get("name") or entry["asset"], "model") + "_link",
                           skipSelect=True)
    root = cmds.ls(root, long=True)[0]
    text_attr(root, LINK, entry["link"])
    text_attr(root, ASSET, entry["asset"])
    if entry.get("content"):
        text_attr(root, CONTENT, entry["content"])
    joints = {j for skin in scene["skins"] for j in skin["joints"]}
    skinned = {n for n, node in enumerate(scene["nodes"]) if node["skin"] is not None}
    made = []
    for n, node in enumerate(scene["nodes"]):
        parent = root if node["parent"] is None else made[node["parent"]]
        kind = "joint" if n in joints else "transform"
        name = cmds.createNode(kind, name=safe(node["name"], kind), parent=parent, skipSelect=True)
        name = cmds.ls(name, long=True)[0]
        made.append(name)
        text_attr(name, NAME, node["name"])
        text_attr(name, MAYA_NAME, name.rsplit("|", 1)[-1])
        if "extras" in node:
            text_attr(name, EXTRAS, json.dumps(node["extras"]))
        if kind == "joint":
            cmds.setAttr(f"{name}.segmentScaleCompensate", False)
        if n in skinned:
            # A skinned mesh follows its bones only. Its own place is ignored
            # by glTF, and Maya would move it twice if it followed a parent.
            cmds.setAttr(f"{name}.inheritsTransform", False)
        else:
            set_local(name, node["t"], node["r"], node["s"])
    shaders = [None] * len(scene["materials"])
    pictures_made = {}
    for n, node in enumerate(scene["nodes"]):
        if node["mesh"] is None:
            continue
        holder = made[n]
        if n in joints:
            holder = cmds.createNode("transform", name=safe(node["name"], "mesh") + "_mesh", parent=holder,
                                     skipSelect=True)
            holder = cmds.ls(holder, long=True)[0]
            text_attr(holder, SHAPE_OF, "1")
            if node["skin"] is not None:
                cmds.setAttr(f"{holder}.inheritsTransform", False)
        mesh = scene["meshes"][node["mesh"]]
        shape, first, faces = make_mesh(mesh, holder)
        at = 0
        for prim, count in zip(mesh["primitives"], faces):
            group = "initialShadingGroup"
            if prim.get("material") is not None:
                if shaders[prim["material"]] is None:
                    shaders[prim["material"]] = make_material(scene, prim["material"], pictures, pictures_made)
                group = shaders[prim["material"]]
            if count:
                cmds.sets(f"{shape}.f[{at}:{at + count - 1}]", edit=True, forceElement=group)
            at += count
        if node["skin"] is not None:
            bind(scene, node, mesh, holder, shape, first, made)
    for n, node in enumerate(scene["nodes"]):
        if n in joints:
            set_local(made[n], node["t"], node["r"], node["s"])
    clips = make_keys(scene, made, rate)
    text_attr(root, CLIPS, json.dumps(clips))
    # What a clip came with that Maya has no place for, such as its moments:
    # given back to the clip of the same name.
    notes = [{"name": clip["name"], "extras": animation["extras"]}
             for clip, animation in zip(clips, scene["animations"]) if "extras" in animation]
    if notes:
        text_attr(root, CLIP_NOTES, json.dumps(notes))
    if scene["lost"]:
        text_attr(root, LOST, json.dumps(scene["lost"]))
    if clips:
        text_attr(root, REST, str(REST_FRAME))
        end = max(clip["end"] for clip in clips)
        cmds.playbackOptions(minTime=REST_FRAME, maxTime=end, animationStartTime=REST_FRAME, animationEndTime=end)
        if make_bookmarks(clips):
            text_attr(root, BOOKMARKS, "1")
    return root


def make_mesh(mesh, holder, weld=True):
    """A Maya mesh under holder, and the first GLB vertex of each Maya vertex.

    A GLB splits a vertex wherever its UVs or normals change. Maya keeps
    those per face corner instead, so GLB vertices in the same place (with
    the same skin) become one Maya vertex and the mesh stays in one piece.
    A triangle left with no area is dropped. Returns the shape, the first
    GLB vertex of each Maya vertex as (primitive, vertex), and each
    primitive's number of faces.
    """
    has_uvs = all(prim.get("uvs") for prim in mesh["primitives"])
    has_normals = all(prim.get("normals") for prim in mesh["primitives"])
    has_colors = any(prim.get("colors") for prim in mesh["primitives"])
    points, first, connects, corners, faces = [], [], [], [], []
    where = {}
    seen = 0
    for p, prim in enumerate(mesh["primitives"]):
        local = []
        skinned = prim.get("joints") is not None and prim.get("weights") is not None
        for i, position in enumerate(prim["positions"]):
            key = (tuple(position), prim["joints"][i], prim["weights"][i]) if skinned else (tuple(position),)
            at = where.get(key) if weld else None
            if at is None:
                at = len(points)
                if weld:
                    where[key] = at
                points.append(om.MPoint(position[0] * CM, position[1] * CM, position[2] * CM))
                first.append((p, i))
            local.append(at)
        count = 0
        indices = prim["indices"]
        for k in range(0, len(indices) - 2, 3):
            triangle = indices[k:k + 3]
            if len({local[i] for i in triangle}) < 3:
                continue
            connects.extend(local[i] for i in triangle)
            corners.extend(seen + i for i in triangle)
            count += 1
        faces.append(count)
        seen += len(prim["positions"])
    require(points and connects, "The GLB has a mesh with no triangles.")
    counts = [3] * (len(connects) // 3)
    fn = om.MFnMesh()
    try:
        fn.create(om.MPointArray(points), counts, connects, parent=object_of(holder))
    except RuntimeError:
        # Maya refuses some shapes a GLB allows, such as an edge shared the
        # same way round by two faces. Unwelded, every corner is its own.
        require(weld, "Maya couldn't make one of the model's meshes.")
        return make_mesh(mesh, holder, weld=False)
    shape = fn.fullPathName()
    every_face = [k // 3 for k in range(len(connects))]
    if has_uvs:
        us = [u for prim in mesh["primitives"] for u, _ in prim["uvs"]]
        vs = [1.0 - v for prim in mesh["primitives"] for _, v in prim["uvs"]]
        fn.setUVs(om.MFloatArray(us), om.MFloatArray(vs))
        fn.assignUVs(counts, corners)
    if has_normals:
        normals = [n for prim in mesh["primitives"] for n in prim["normals"]]
        fn.setFaceVertexNormals(om.MVectorArray([om.MVector(*normals[c]) for c in corners]), every_face, connects)
    if has_colors:
        colors = [c for prim in mesh["primitives"]
                  for c in prim.get("colors") or [(1.0, 1.0, 1.0, 1.0)] * len(prim["positions"])]
        name = fn.createColorSet("colorSet1", False)
        fn.setCurrentColorSetName(name)
        fn.setFaceVertexColors(om.MColorArray([om.MColor(colors[c]) for c in corners]), every_face, connects)
    short = holder.rsplit("|", 1)[-1] + "Shape"
    shape = cmds.rename(shape, short)
    shape = cmds.ls(shape, long=True)[0]
    text_attr(shape, NAME, mesh["name"])
    return shape, first, faces


def make_material(scene, index, pictures, made):
    material = scene["materials"][index]
    for n, image in enumerate(scene["images"]):
        if n not in made:
            ending = ".png" if image["mime"] == "image/png" else ".jpg"
            path = os.path.join(pictures, f"{n}{ending}")
            with open(path, "wb") as file:
                file.write(image["data"])
            made[n] = path
    shader = cmds.shadingNode("standardSurface", asShader=True, name=safe(material["name"], "material"))
    group = cmds.sets(renderable=True, noSurfaceShader=True, empty=True, name=shader + "SG")
    cmds.connectAttr(f"{shader}.outColor", f"{group}.surfaceShader")
    color = material["color"]
    cmds.setAttr(f"{shader}.base", 1.0)
    cmds.setAttr(f"{shader}.baseColor", *color[:3], type="double3")
    cmds.setAttr(f"{shader}.metalness", material["metal"])
    cmds.setAttr(f"{shader}.specularRoughness", material["rough"])
    emissive = material["emissive"]
    if any(emissive):
        cmds.setAttr(f"{shader}.emission", 1.0)
        cmds.setAttr(f"{shader}.emissionColor", *emissive, type="double3")
    if material["alpha_mode"] == "BLEND" and color[3] < 1:
        cmds.setAttr(f"{shader}.opacity", color[3], color[3], color[3], type="double3")
    note = {k: material[k] for k in ("name", "alpha_mode", "alpha_cutoff", "double_sided",
                                     "normal_scale", "occlusion_strength")}
    note["alpha"] = color[3]
    if "extras" in material:
        note["extras"] = material["extras"]
    maps = material["maps"]

    def texture(slot):
        info = maps[slot]
        node = cmds.shadingNode("file", asTexture=True, isColorManaged=True, name=f"{shader}_{slot}")
        placer = cmds.shadingNode("place2dTexture", asUtility=True, name=f"{shader}_{slot}_place")
        cmds.connectAttr(f"{placer}.outUV", f"{node}.uvCoord")
        cmds.connectAttr(f"{placer}.outUvFilterSize", f"{node}.uvFilterSize")
        cmds.setAttr(f"{node}.fileTextureName", made[info["image"]], type="string")
        if slot not in ("base", "emissive"):
            cmds.setAttr(f"{node}.colorSpace", "Raw", type="string")
        if info.get("sampler"):
            text_attr(node, SAMPLER, json.dumps(info["sampler"]))
            if info["sampler"].get("magFilter") == 9728:
                cmds.setAttr(f"{node}.filterType", 0)
        return node

    if "base" in maps:
        node = texture("base")
        cmds.setAttr(f"{node}.colorGain", *color[:3], type="double3")
        cmds.connectAttr(f"{node}.outColor", f"{shader}.baseColor", force=True)
    if "metal_rough" in maps:
        node = texture("metal_rough")
        cmds.connectAttr(f"{node}.outColorB", f"{shader}.metalness", force=True)
        cmds.connectAttr(f"{node}.outColorG", f"{shader}.specularRoughness", force=True)
        note["metal"], note["rough"] = material["metal"], material["rough"]
    if "normal" in maps:
        node = texture("normal")
        bump = cmds.shadingNode("bump2d", asUtility=True, name=f"{shader}_normal_bump")
        cmds.setAttr(f"{bump}.bumpInterp", 1)
        cmds.setAttr(f"{bump}.bumpDepth", material["normal_scale"])
        cmds.connectAttr(f"{node}.outAlpha", f"{bump}.bumpValue")
        cmds.connectAttr(f"{bump}.outNormal", f"{shader}.normalCamera")
    if "occlusion" in maps:
        node = texture("occlusion")
        cmds.addAttr(shader, longName=OCCLUSION, attributeType="float3", usedAsColor=True)
        for axis in "RGB":
            cmds.addAttr(shader, longName=OCCLUSION + axis, attributeType="float", parent=OCCLUSION)
        cmds.connectAttr(f"{node}.outColor", f"{shader}.{OCCLUSION}")
    if "emissive" in maps:
        node = texture("emissive")
        cmds.setAttr(f"{node}.colorGain", *emissive, type="double3")
        cmds.setAttr(f"{shader}.emission", 1.0)
        cmds.connectAttr(f"{node}.outColor", f"{shader}.emissionColor", force=True)
    text_attr(shader, MATERIAL, json.dumps(note))
    return group


def bind(scene, node, mesh, holder, shape, first, made):
    """Skin the mesh to its bones in the pose its inverse bind matrices give."""
    skin = scene["skins"][node["skin"]]
    bones = [made[j] for j in skin["joints"]]
    for j in sorted(skin["joints"], key=lambda j: made[j].count("|")):
        world = maths.inverse(skin["ibms"][skin["joints"].index(j)])
        require(world is not None, glb.DAMAGED)
        cmds.xform(made[j], worldSpace=True, matrix=scaled(world, CM))
    cluster = cmds.skinCluster(bones + [holder], toSelectedBones=True, bindMethod=0, skinMethod=0,
                               normalizeWeights=1, maximumInfluences=4, obeyMaxInfluences=False,
                               removeUnusedInfluence=False, name=holder.rsplit("|", 1)[-1] + "_skin")[0]
    fn = oma.MFnSkinCluster(object_of(cluster))
    order = [p.fullPathName() for p in fn.influenceObjects()]
    column = {j: order.index(bones[j]) for j in range(len(bones))}
    weights = []
    for p, i in first:
        prim = mesh["primitives"][p]
        require(prim.get("joints") is not None and prim.get("weights") is not None, glb.DAMAGED)
        row = [0.0] * len(order)
        for j, w in zip(prim["joints"][i], prim["weights"][i]):
            require(0 <= j < len(bones), glb.DAMAGED)
            row[column[j]] += w
        weights.extend(row)
    count = len(first)
    components = om.MFnSingleIndexedComponent()
    every = components.create(om.MFn.kMeshVertComponent)
    components.addElements(list(range(count)))
    fn.setWeights(path_of(shape), every, om.MIntArray(list(range(len(order)))), om.MDoubleArray(weights), False)


def make_keys(scene, made, rate):
    """Lay the clips one after another on Maya's time line, after the rest pose."""
    curves = {}
    clips = []
    start = REST_FRAME + GAP
    for animation in scene["animations"]:
        length = max((t for c in animation["channels"] for t in c["times"]), default=0.0)
        end = start + round(length * rate)
        clips.append({"name": animation["name"] or f"clip{len(clips) + 1}", "start": start, "end": end})
        for channel in animation["channels"]:
            node = scene["nodes"][channel["node"]]
            target = made[channel["node"]]
            names = ATTRS[channel["path"]]
            rows = []
            before = maths.euler_of(node["r"])
            for value in channel["values"]:
                if channel["path"] == "translation":
                    rows.append(tuple(v * CM for v in value))
                elif channel["path"] == "rotation":
                    before = maths.nearest_euler(maths.euler_of(value), before)
                    rows.append(before)
                else:
                    rows.append(tuple(value))
            frames = [start + t * rate for t in channel["times"]]
            for axis, attr in enumerate(names):
                keys = curves.setdefault((target, attr), [])
                keys.append((frames, [row[axis] for row in rows], channel["step"]))
        start = end + GAP
    for (target, attr), runs in curves.items():
        rest = cmds.getAttr(f"{target}.{attr}")
        key_curve(target, attr, [([REST_FRAME], [rest], False)] + runs)
    return clips


def key_curve(target, attr, runs):
    plug = om.MFnDependencyNode(object_of(target)).findPlug(attr, False)
    kind = {"t": oma.MFnAnimCurve.kAnimCurveTL, "r": oma.MFnAnimCurve.kAnimCurveTA}.get(
        attr[0], oma.MFnAnimCurve.kAnimCurveTU)
    curve = oma.MFnAnimCurve()
    curve.create(plug, kind)
    for frames, values, step in runs:
        if attr[0] == "r":
            values = [v * 3.141592653589793 / 180.0 for v in values]
        times = om.MTimeArray([om.MTime(f, om.MTime.uiUnit()) for f in frames])
        curve.addKeys(times, om.MDoubleArray(values), oma.MFnAnimCurve.kTangentLinear,
                      oma.MFnAnimCurve.kTangentStep if step else oma.MFnAnimCurve.kTangentLinear,
                      True)


def make_bookmarks(clips):
    """One named time slider bookmark for each clip, when Maya has them."""
    try:
        if not cmds.pluginInfo("timeSliderBookmark", query=True, loaded=True):
            cmds.loadPlugin("timeSliderBookmark", quiet=True)
        for clip in clips:
            mark = cmds.createNode("timeSliderBookmark", name="clip_" + safe(clip["name"], "clip"), skipSelect=True)
            cmds.setAttr(f"{mark}.name", clip["name"], type="string")
            cmds.setAttr(f"{mark}.timeRangeStart", clip["start"])
            cmds.setAttr(f"{mark}.timeRangeStop", clip["end"])
        return True
    except RuntimeError:
        return False


# Reading -------------------------------------------------------------------

def clips_of(root):
    """The clips: the named bookmarks on the time slider, or those noted at import."""
    if read_text(root, BOOKMARKS) == "1" and cmds.pluginInfo("timeSliderBookmark", query=True, loaded=True):
        clips = []
        for mark in cmds.ls(type="timeSliderBookmark") or []:
            start = cmds.getAttr(f"{mark}.timeRangeStart")
            end = cmds.getAttr(f"{mark}.timeRangeStop")
            name = cmds.getAttr(f"{mark}.name") or mark
            clips.append({"name": name, "start": int(round(start)), "end": int(round(end))})
        return sorted(clips, key=lambda c: (c["start"], c["name"]))
    noted = read_note(root, CLIPS)
    if isinstance(noted, list):
        return [c for c in noted if isinstance(c, dict) and isinstance(c.get("name"), str)
                and type(c.get("start")) is int and type(c.get("end")) is int]
    return []


def rest_of(root):
    value = read_text(root, REST)
    return int(value) if value and value.lstrip("-").isdigit() else None


def tree(root):
    """The transforms and joints under root, parents first, as long names."""
    out = []
    stack = [root]
    while stack:
        node = stack.pop()
        children = [c for c in cmds.listRelatives(node, children=True, fullPath=True) or []
                    if cmds.nodeType(c) in NODES]
        if node != root:
            out.append(node)
        stack.extend(reversed(children))
    return out


def exported_name(node):
    short = node.rsplit("|", 1)[-1]
    if read_text(node, MAYA_NAME) == short:
        original = read_text(node, NAME)
        if original is not None:
            return original
    return short.rsplit(":", 1)[-1]


def shape_holder(node):
    """A transform the bridge made to hold a joint's mesh, still as it made it."""
    return (read_text(node, SHAPE_OF) == "1" and not tree(node)
            and maths.close(cmds.getAttr(f"{node}.matrix"), maths.IDENTITY, 1e-6))


def meshes_under(node):
    return [s for s in cmds.listRelatives(node, shapes=True, fullPath=True, noIntermediate=True) or []
            if cmds.nodeType(s) == "mesh"]


def skin_of(shape):
    found = cmds.ls(cmds.listHistory(shape) or [], type="skinCluster") or []
    return found[0] if found else None


def local_matrix(node, time):
    if cmds.getAttr(f"{node}.inheritsTransform"):
        return cmds.getAttr(f"{node}.matrix", time=time) if time is not None else cmds.getAttr(f"{node}.matrix")
    world = cmds.getAttr(f"{node}.worldMatrix", time=time) if time is not None else cmds.getAttr(f"{node}.worldMatrix")
    parent = cmds.listRelatives(node, parent=True, fullPath=True)
    if not parent:
        return world
    above = (cmds.getAttr(f"{parent[0]}.worldMatrix", time=time) if time is not None
             else cmds.getAttr(f"{parent[0]}.worldMatrix"))
    inverse = maths.inverse(above)
    require(inverse is not None, "Undo a zero scale above a part of the model, then save again.")
    return maths.multiply(world, inverse)


def trs(matrix):
    t, r, s = maths.decompose(matrix)
    return tuple(c / CM for c in t), r, s


def read(root):
    """The plain description of the model under root."""
    prepare()
    rate = fps()
    rest = rest_of(root)
    scene = {"nodes": [], "meshes": [], "materials": [], "images": [], "skins": [], "animations": []}
    nodes = [n for n in tree(root) if not shape_holder(n)]
    index = {n: i for i, n in enumerate(nodes)}
    for node in nodes:
        parent = node.rsplit("|", 1)[0]
        t, r, s = trs(local_matrix(node, rest))
        entry = {"name": exported_name(node), "parent": index.get(parent), "t": t, "r": r, "s": s,
                 "mesh": None, "skin": None}
        extras = read_note(node, EXTRAS)
        if extras is not None:
            entry["extras"] = extras
        scene["nodes"].append(entry)
    materials, pictures = {}, {}
    for node in nodes:
        shapes = meshes_under(node)
        for child in cmds.listRelatives(node, children=True, fullPath=True) or []:
            if cmds.nodeType(child) == "transform" and shape_holder(child):
                shapes += meshes_under(child)
        if not shapes:
            continue
        skins = {skin_of(s) for s in shapes}
        require(len(skins) == 1, "Keep a skinned mesh in an object of its own, then save again.")
        cluster = skins.pop()
        mesh = {"name": read_text(shapes[0], NAME) or exported_name(node), "primitives": []}
        skin = None
        if cluster:
            skin = read_skin(cluster, index, scene)
            # glTF places a skinned mesh by its bones alone, so its own place
            # goes, and anything under it takes that place on instead.
            entry = scene["nodes"][index[node]]
            place = maths.compose(entry["t"], entry["r"], entry["s"])
            for child in scene["nodes"]:
                if child["parent"] == index[node]:
                    t, r, s = maths.decompose(maths.multiply(maths.compose(child["t"], child["r"], child["s"]),
                                                             place))
                    child.update(t=t, r=r, s=s)
            entry.update(skin=skin, t=(0.0, 0.0, 0.0), r=(0.0, 0.0, 0.0, 1.0), s=(1.0, 1.0, 1.0))
        for shape in shapes:
            read_mesh(shape, cluster, mesh, scene, materials, pictures)
        if mesh["primitives"]:
            scene["meshes"].append(mesh)
            scene["nodes"][index[node]]["mesh"] = len(scene["meshes"]) - 1
        elif skin is not None:
            scene["nodes"][index[node]]["skin"] = None
    scene["animations"] = read_keys(root, nodes, rate)
    return scene


def read_skin(cluster, index, scene):
    fn = oma.MFnSkinCluster(object_of(cluster))
    bones = [p.fullPathName() for p in fn.influenceObjects()]
    require(all(b in index for b in bones), SIDE)
    ibms = []
    for bone in bones:
        logical = fn.indexForInfluenceObject(path_of(bone))
        ibms.append(scaled(cmds.getAttr(f"{cluster}.bindPreMatrix[{logical}]"), 1 / CM))
    scene["skins"].append({"name": cluster.rsplit("|", 1)[-1], "joints": [index[b] for b in bones], "ibms": ibms})
    return len(scene["skins"]) - 1


def skin_rows(cluster, path, count):
    """The cluster's bones, and each vertex's weight for each of them, in Maya's order."""
    fn = oma.MFnSkinCluster(object_of(cluster))
    bones = [p.fullPathName() for p in fn.influenceObjects()]
    components = om.MFnSingleIndexedComponent()
    every = components.create(om.MFn.kMeshVertComponent)
    components.addElements(list(range(count)))
    values, width = fn.getWeights(path, every)
    require(width == len(bones), SIDE)
    return fn, bones, [list(values[v * width:(v + 1) * width]) for v in range(count)]


def unskinned(cluster, fn, bones, rows):
    """For each vertex, how to take it from where the skin has it now to where it was bound.

    The mesh is read where the skin was bound by undoing the skin on each
    point, so no bone is moved: a rig's IK, constraints or keys would put a
    moved bone straight back. Maya's skin moves a point bound at p (in the
    world) to the sum of w * p * bindPreMatrix * the bone's world matrix,
    and leaves it in the mesh's own space through the matrix the mesh had
    when it was bound (geomMatrix). Each vertex gives back two matrices:
    the one that takes its point to where it was bound in the world, as
    glTF keeps a skinned mesh, and the one its normal is turned by.
    """
    require(cmds.getAttr(f"{cluster}.skinningMethod") == 0,
            "Set the skin's method to Classic Linear (Skin > Edit Smooth Skin), then save again.")
    geometry = cmds.getAttr(f"{cluster}.geomMatrix")
    unplaced = maths.inverse(geometry)
    require(unplaced is not None, "The skinned mesh was bound with a zero scale. Bind it again, then save.")
    moves = []
    for bone in bones:
        logical = fn.indexForInfluenceObject(path_of(bone))
        moves.append(maths.multiply(cmds.getAttr(f"{cluster}.bindPreMatrix[{logical}]"),
                                    cmds.getAttr(f"{bone}.worldMatrix")))
    out = []
    for row in rows:
        blend = [0.0] * 16
        for weight, move in zip(row, moves):
            if weight:
                blend = [a + weight * b for a, b in zip(blend, move)]
        blend[3] = blend[7] = blend[11] = 0.0
        blend[15] = 1.0
        back = maths.inverse(blend)
        require(back is not None, "Give every point of the skin some weight on a bone, then save again.")
        out.append((maths.multiply(geometry, back), maths.multiply(blend, unplaced)))
    return out


def moved(point, matrix):
    return tuple(sum(point[k] * matrix[k * 4 + c] for k in range(3)) + matrix[12 + c] for c in range(3))


def turned(normal, matrix):
    """A normal moved by the inverse of matrix: times its transpose, then made unit length."""
    out = [sum(normal[k] * matrix[c * 4 + k] for k in range(3)) for c in range(3)]
    length = sum(c * c for c in out) ** 0.5
    return tuple(c / length for c in out) if length else tuple(normal)


def read_mesh(shape, cluster, mesh, scene, materials, pictures):
    path = path_of(shape)
    fn = om.MFnMesh(path)
    points = [(p.x, p.y, p.z) for p in fn.getPoints(om.MSpace.kObject)]
    normals = [tuple(n) for n in fn.getNormals(om.MSpace.kObject)]
    counts, connects = fn.getVertices()
    face_of = []
    for face, count in enumerate(counts):
        face_of.extend([face] * count)
    _, corners = fn.getTriangleOffsets()
    _, uv_ids = fn.getAssignedUVs() if fn.numUVs() else ([], [])
    us, vs = fn.getUVs() if fn.numUVs() else ([], [])
    has_uvs = bool(uv_ids) and len(uv_ids) == len(connects)
    _, normal_ids = fn.getNormalIds()
    corner_normals = [normals[i] for i in normal_ids]
    colors = None
    if fn.numColorSets:
        # An unset colour reads back as -1: such a corner is plain white.
        raw = [tuple(c) for c in fn.getFaceVertexColors(fn.currentColorSetName())]
        colors = [c if c[3] >= 0 else (1.0, 1.0, 1.0, 1.0) for c in raw]
        if len(colors) != len(connects) or all(c[3] < 0 for c in raw):
            colors = None
    weights = None
    if cluster:
        skin_fn, skin_bones, rows = skin_rows(cluster, path, fn.numVertices)
        skins = unskinned(cluster, skin_fn, skin_bones, rows)
        points = [moved(p, skins[v][0]) for v, p in enumerate(points)]
        corner_normals = [turned(n, skins[connects[c]][1]) for c, n in enumerate(corner_normals)]
        weights = read_weights(rows, skin_bones, scene)
    points = [tuple(c / CM for c in p) for p in points]
    shaders, face_shader = fn.getConnectedShaders(0)
    groups = [om.MFnDependencyNode(s).name() for s in shaders]
    prims = {}
    for corner in corners:
        face = face_of[corner]
        slot = face_shader[face] if face < len(face_shader) else -1
        group = groups[slot] if 0 <= slot < len(groups) else None
        prim = prims.get(group)
        if prim is None:
            prim = prims[group] = {"positions": [], "normals": [], "indices": [], "seen": {}}
            if has_uvs:
                prim["uvs"] = []
            if colors:
                prim["colors"] = []
            if weights:
                prim["joints"], prim["weights"] = [], []
            material = material_of(group, scene, materials, pictures)
            if material is not None:
                prim["material"] = material
        vertex = connects[corner]
        normal = corner_normals[corner]
        key = (vertex, uv_ids[corner] if has_uvs else None, normal, colors[corner] if colors else None)
        at = prim["seen"].get(key)
        if at is None:
            at = prim["seen"][key] = len(prim["positions"])
            prim["positions"].append(points[vertex])
            prim["normals"].append(normal)
            if has_uvs:
                prim["uvs"].append((us[uv_ids[corner]], 1.0 - vs[uv_ids[corner]]))
            if colors:
                prim["colors"].append(colors[corner])
            if weights:
                prim["joints"].append(weights[vertex][0])
                prim["weights"].append(weights[vertex][1])
        prim["indices"].append(at)
    for group in sorted(prims, key=lambda g: (g is None, g or "")):
        prim = prims[group]
        del prim["seen"]
        mesh["primitives"].append(prim)


def read_weights(rows, bones, scene):
    """The four strongest bones of each vertex, as glTF keeps them."""
    skin = scene["skins"][-1]
    out = []
    for row in rows:
        pairs = sorted(((w, j) for j, w in enumerate(row) if w > 0), key=lambda p: (-p[0], p[1]))[:4]
        total = sum(w for w, _ in pairs)
        if total <= 0:
            pairs, total = [(1.0, 0)], 1.0
        pairs += [(0.0, 0)] * (4 - len(pairs))
        out.append((tuple(j for _, j in pairs), tuple(w / total for w, _ in pairs)))
    require(len(bones) == len(skin["joints"]), SIDE)
    return out


def connected(plug):
    found = cmds.listConnections(plug, source=True, destination=False, plugs=False) or []
    return found[0] if found else None


def first_attr(node, names):
    for name in names:
        if cmds.attributeQuery(name, node=node, exists=True):
            return name
    return None


def material_of(group, scene, materials, pictures):
    if group is None or group == "initialShadingGroup":
        return None
    if group in materials:
        return materials[group]
    shader = connected(f"{group}.surfaceShader")
    if not shader:
        materials[group] = None
        return None
    note = read_note(shader, MATERIAL) or {}
    out = {"name": note.get("name") if isinstance(note.get("name"), str) else shader,
           "alpha_mode": note.get("alpha_mode", "OPAQUE"), "alpha_cutoff": note.get("alpha_cutoff", 0.5),
           "double_sided": note.get("double_sided", False), "normal_scale": note.get("normal_scale", 1.0),
           "occlusion_strength": note.get("occlusion_strength", 1.0), "maps": {}}
    if out["alpha_mode"] not in ("OPAQUE", "MASK", "BLEND"):
        out["alpha_mode"] = "OPAQUE"
    color_attr = first_attr(shader, ("baseColor", "color"))
    color = (1.0, 1.0, 1.0)
    if color_attr:
        source = connected(f"{shader}.{color_attr}")
        if source and cmds.nodeType(source) == "file":
            out["maps"]["base"] = picture(source, scene, pictures)
            color = tuple(cmds.getAttr(f"{source}.colorGain")[0])
        else:
            color = tuple(cmds.getAttr(f"{shader}.{color_attr}")[0])
    weight = cmds.getAttr(f"{shader}.base") if first_attr(shader, ("base",)) and color_attr == "baseColor" else 1.0
    alpha = note.get("alpha", 1.0) if isinstance(note.get("alpha"), (int, float)) else 1.0
    out["color"] = tuple(min(1.0, max(0.0, c * weight)) for c in color) + (alpha,)
    metal_attr = first_attr(shader, ("metalness", "baseMetalness"))
    rough_attr = first_attr(shader, ("specularRoughness",))
    out["metal"], out["rough"] = (0.0, 0.5) if not metal_attr else (1.0, 1.0)
    metal_source = connected(f"{shader}.{metal_attr}") if metal_attr else None
    if metal_source and cmds.nodeType(metal_source) == "file":
        out["maps"]["metal_rough"] = picture(metal_source, scene, pictures)
        out["metal"] = note.get("metal", 1.0)
        out["rough"] = note.get("rough", 1.0)
    else:
        if metal_attr:
            out["metal"] = cmds.getAttr(f"{shader}.{metal_attr}")
        if rough_attr:
            out["rough"] = cmds.getAttr(f"{shader}.{rough_attr}")
    bump = connected(f"{shader}.normalCamera") if first_attr(shader, ("normalCamera",)) else None
    if bump and cmds.nodeType(bump) == "bump2d":
        source = connected(f"{bump}.bumpValue")
        if source and cmds.nodeType(source) == "file":
            out["maps"]["normal"] = picture(source, scene, pictures)
            out["normal_scale"] = cmds.getAttr(f"{bump}.bumpDepth")
    if first_attr(shader, (OCCLUSION,)):
        source = connected(f"{shader}.{OCCLUSION}")
        if source and cmds.nodeType(source) == "file":
            out["maps"]["occlusion"] = picture(source, scene, pictures)
    emission_attr = first_attr(shader, ("emissionColor", "incandescence"))
    emissive = (0.0, 0.0, 0.0)
    if emission_attr:
        strength = cmds.getAttr(f"{shader}.emission") if emission_attr == "emissionColor" else 1.0
        source = connected(f"{shader}.{emission_attr}")
        if source and cmds.nodeType(source) == "file":
            out["maps"]["emissive"] = picture(source, scene, pictures)
            emissive = tuple(c * strength for c in cmds.getAttr(f"{source}.colorGain")[0])
        else:
            emissive = tuple(c * strength for c in cmds.getAttr(f"{shader}.{emission_attr}")[0])
    out["emissive"] = tuple(min(1.0, max(0.0, c)) for c in emissive)
    for key in ("metal", "rough", "alpha_cutoff", "normal_scale", "occlusion_strength"):
        if not isinstance(out[key], (int, float)) or not maths.finite([out[key]]):
            out[key] = 1.0
        out[key] = float(out[key])
    out["double_sided"] = bool(out["double_sided"])
    if "extras" in note:
        out["extras"] = note["extras"]
    scene["materials"].append(out)
    materials[group] = len(scene["materials"]) - 1
    return materials[group]


def picture(texture, scene, pictures):
    """The image of a Maya file texture, read from its file."""
    path = cmds.getAttr(f"{texture}.fileTextureName") or ""
    missing = "One of the model's textures is missing, or isn't a PNG or JPEG file. Fix it in Maya, then save again."
    # Asking for one on another computer would sign in to that computer.
    require(not path.replace("\\", "/").startswith("//"),
            "One of the model's textures is on another computer. Copy it to this one and choose the copy in Maya, "
            "then save again.")
    try:
        real = os.path.realpath(path)
        require(path and os.path.isfile(real) and os.path.getsize(real) <= MOST_PICTURE, missing)
        if real not in pictures:
            with open(real, "rb") as file:
                data = file.read(MOST_PICTURE + 1)
            try:
                mime = glb.picture_kind(data)
            except Problem:
                raise Problem(missing) from None
            scene["images"].append({"name": os.path.splitext(os.path.basename(real))[0][:64], "mime": mime,
                                    "data": data})
            pictures[real] = len(scene["images"]) - 1
            if not ours(real):
                scene.setdefault("outside", []).append(os.path.basename(real))
    except OSError:
        raise Problem(missing) from None
    out = {"image": pictures[real]}
    sampler = read_note(texture, SAMPLER)
    if isinstance(sampler, dict):
        out["sampler"] = {k: v for k, v in sampler.items()
                          if k in ("magFilter", "minFilter", "wrapS", "wrapT") and type(v) is int}
    elif cmds.getAttr(f"{texture}.filterType") == 0:
        out["sampler"] = {"magFilter": 9728, "minFilter": 9728}
    return out


def animated(node, attrs, start, end):
    return bool(cmds.keyframe(node, query=True, attribute=list(attrs), time=(start, end), keyframeCount=True))


def read_keys(root, nodes, rate):
    clips = clips_of(root)
    if not clips:
        keyed = [n for n in nodes if animated(n, ATTRS["translation"] + ATTRS["rotation"] + ATTRS["scale"],
                                              -1e9, 1e9)]
        if not keyed:
            return []
        start = int(cmds.playbackOptions(query=True, minTime=True))
        end = int(cmds.playbackOptions(query=True, maxTime=True))
        clips = [{"name": "Take", "start": start, "end": end}]
    out = []
    notes = read_note(root, CLIP_NOTES)
    notes = [n for n in notes if isinstance(n, dict)] if isinstance(notes, list) else []
    require(sum(max(0, clip["end"] - clip["start"]) for clip in clips) <= glb.MOST_SECONDS * rate, glb.TOO_LONG)
    for clip in clips:
        start, end = clip["start"], clip["end"]
        require(end >= start, "Give each clip's bookmark an end after its start, then save again.")
        channels = []
        for n, node in enumerate(nodes):
            paths = [path for path, attrs in ATTRS.items() if animated(node, attrs, start, end)]
            if not paths:
                continue
            frames = list(range(start, end + 1))
            samples = [trs(local_matrix(node, f)) for f in frames]
            times = [(f - start) / rate for f in frames]
            for path in paths:
                at = {"translation": 0, "rotation": 1, "scale": 2}[path]
                values = [s[at] for s in samples]
                if path == "rotation":
                    for i in range(1, len(values)):
                        if sum(a * b for a, b in zip(values[i - 1], values[i])) < 0:
                            values[i] = tuple(-c for c in values[i])
                step = stepped(node, ATTRS[path], start, end)
                if step:
                    keys = sorted(set(int(round(k)) for k in cmds.keyframe(
                        node, query=True, attribute=list(ATTRS[path]), time=(start, end), timeChange=True) or []))
                    keys = [k for k in keys if start <= k <= end] or [start]
                    kt = [(k - start) / rate for k in keys]
                    kv = [values[k - start] for k in keys]
                else:
                    kt, kv = maths.thin(times, values, path == "rotation")
                channels.append({"node": n, "path": path, "times": kt, "values": kv, "step": step})
        if channels:
            made = {"name": clip["name"], "channels": channels}
            for note in notes:
                if note.get("name") == clip["name"] and "extras" in note:
                    made["extras"] = note["extras"]
            out.append(made)
    return out


def stepped(node, attrs, start, end):
    kinds = cmds.keyTangent(node, query=True, attribute=list(attrs), time=(start, end), outTangentType=True) or []
    return bool(kinds) and all(kind == "step" for kind in kinds)


def export(root, folder, entry, change=None):
    """Read the model under root and publish it as entry's GLB in the job folder.

    change, when given, may alter the description first. If it returns
    False nothing is published. Returns the description.
    """
    scene = read(root)
    require(scene["meshes"], "Put the model's mesh inside its linked group, then save again.")
    if change is not None and change(scene) is False:
        return scene
    publish(scene, folder, entry)
    return scene


def publish(scene, folder, entry):
    """Write scene as entry's GLB, read it back, and only then put it in back/."""
    data = glb.write(scene)
    temp = os.path.join(folder, f".{entry['asset']}.maya.glb")
    with open(temp, "wb") as file:
        file.write(data)
    try:
        glb.read(temp)
        os.replace(temp, os.path.join(folder, entry["back"]))
    finally:
        if os.path.exists(temp):
            os.unlink(temp)


def from_glb(folder, entry, pictures):
    """A new Maya scene holding the model Studio sent, under its linked group."""
    scene = glb.read(os.path.join(folder, entry["file"]))
    cmds.file(new=True, force=True)
    os.makedirs(pictures, exist_ok=True)
    return build(scene, entry, pictures)


def from_file(path, entry):
    """Open the kept Maya file, without running the script nodes saved in it.

    Its expressions still run, as Maya works them out while it draws.
    """
    cmds.file(path, open=True, force=True, executeScriptNodes=False)
    return find_root(entry)


def describe(scene):
    """A short line of what a model holds, for Studio."""
    bones = len({j for skin in scene["skins"] for j in skin["joints"]})
    parts = [f"{glb.triangles(scene):,} triangles"]
    if bones:
        parts.append(f"{bones} bones")
    if scene["animations"]:
        clips = len(scene["animations"])
        parts.append(f"{clips} clip{'s' if clips != 1 else ''}")
    return ", ".join(parts) + outside(scene)


def outside(scene):
    """Which pictures a save took from outside the bridge's own folders, if any."""
    names = scene.get("outside") or []
    if not names:
        return ""
    more = f" and {len(names) - 3} more" if len(names) > 3 else ""
    return f", with {', '.join(short(n) for n in names[:3])}{more} from outside the model"


def lost(root):
    """What the model Studio sent has that a save from Maya goes back without."""
    names = read_note(root, LOST)
    names = [short(n) for n in names if isinstance(n, str)] if isinstance(names, list) else []
    return (f" This model uses {', '.join(names)}, which the bridge can't carry through Maya, so what comes back "
            "goes without." if names else "")
