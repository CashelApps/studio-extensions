"""A small stand-in for the parts of Maya's Python modules the Maya bridge uses.

No Maya is needed. The stand-in keeps a scene of nodes in memory: a DAG of
transforms, joints and meshes with Maya's own conventions (centimetres,
rotate order xyz, matrices as flat row-major lists with the move in places
12 to 14), shading nodes, skin clusters that really deform their mesh,
animation curves that really evaluate, time slider bookmarks, and files
saved and opened with pickle. Each command checks its flags against the
ones Maya's documentation gives, so a misspelled flag fails here too.

install() puts the modules in sys.modules; reset() starts a new session.
"""

import math
import pickle
import re
import sys
import types

import cashel_maths as maths  # noqa: F401 - the bridge's own, put on sys.path by the tests

API_VERSION = 20250000
RATES = {"game": 15, "film": 24, "pal": 25, "ntsc": 30, "show": 48, "palf": 50, "ntscf": 60}
DAG = {"transform", "joint", "mesh"}
TRANSFORMS = {"transform", "joint"}
VECTORS = {"translate": ("translateX", "translateY", "translateZ"),
           "rotate": ("rotateX", "rotateY", "rotateZ"),
           "scale": ("scaleX", "scaleY", "scaleZ")}
SHORT = {"tx": "translateX", "ty": "translateY", "tz": "translateZ", "rx": "rotateX", "ry": "rotateY",
         "rz": "rotateZ", "sx": "scaleX", "sy": "scaleY", "sz": "scaleZ"}
COLOURS = {"baseColor", "color", "emissionColor", "incandescence", "colorGain", "opacity"}
DEFAULTS = {
    "transform": {"inheritsTransform": True},
    "joint": {"inheritsTransform": True, "segmentScaleCompensate": True},
    "standardSurface": {"base": 0.8, "baseColor": (0.8, 0.8, 0.8), "metalness": 0.0, "specularRoughness": 0.2,
                        "emission": 0.0, "emissionColor": (1.0, 1.0, 1.0), "opacity": (1.0, 1.0, 1.0)},
    "lambert": {"color": (0.5, 0.5, 0.5), "incandescence": (0.0, 0.0, 0.0)},
    "file": {"fileTextureName": "", "colorGain": (1.0, 1.0, 1.0), "colorSpace": "sRGB", "filterType": 1},
    "place2dTexture": {},
    "bump2d": {"bumpInterp": 0, "bumpDepth": 1.0},
    "shadingEngine": {},
    "skinCluster": {},
    "timeSliderBookmark": {"name": "", "timeRangeStart": 0.0, "timeRangeStop": 0.0},
    "parentConstraint": {},
}
# The attributes each node type has, beyond the ones above and user ones.
BUILT_IN = {
    "transform": {"translate", "rotate", "scale", "matrix", "worldMatrix"} | set(SHORT.values()),
    "joint": {"translate", "rotate", "scale", "matrix", "worldMatrix", "jointOrient"} | set(SHORT.values()),
    "standardSurface": {"outColor", "normalCamera"},
    "lambert": {"outColor", "normalCamera"},
    "file": {"outColor", "outColorR", "outColorG", "outColorB", "outAlpha", "uvCoord", "uvFilterSize"},
    "place2dTexture": {"outUV", "outUvFilterSize"},
    "bump2d": {"bumpValue", "outNormal"},
    "shadingEngine": {"surfaceShader"},
}


class State:
    """Everything Maya would hold in one session."""

    def __init__(self):
        self.nodes = {}           # id -> Node
        self.next_id = 1
        self.scene_name = ""
        self.time = 1.0
        self.unit = "film"
        self.linear = "cm"
        self.angle = "deg"
        self.playback = {"minTime": 1.0, "maxTime": 120.0, "animationStartTime": 1.0, "animationEndTime": 120.0}
        self.plugins = set()
        self.can_bookmark = True
        self.calls = []
        self.messages = []
        self.callbacks = []
        self.deferred = []
        self.initialized = False
        # Maya refuses some welded shapes: a mesh with fewer points than this fails.
        self.refuse_weld = 0


class Node:
    def __init__(self, kind, name, parent=None):
        self.id = None
        self.kind = kind
        self.name = name
        self.parent = parent      # id or None
        self.children = []        # ids
        self.values = dict(DEFAULTS.get(kind, {}))
        if kind in TRANSFORMS:
            for attr in ("translateX", "translateY", "translateZ", "rotateX", "rotateY", "rotateZ"):
                self.values[attr] = 0.0
            for attr in ("scaleX", "scaleY", "scaleZ"):
                self.values[attr] = 1.0
        self.user = {}            # name -> {"type": ..., "value": ..., "parent": ...}
        self.inputs = {}          # attr -> (node id, attr)
        self.curves = {}          # long attr -> [[frame, value, step]]
        self.drivers = {}         # long attr -> ("wave", amplitude, speed, offset)
        self.mesh = None          # for meshes: a dict
        self.skin = None          # for skin clusters: a dict


S = State()


def defaults():
    """The nodes every new Maya scene starts with."""
    shader = add("lambert", "lambert1")
    group = add("shadingEngine", "initialShadingGroup")
    group.inputs["surfaceShader"] = (shader.id, "outColor")


def reset():
    global S
    keep = S.calls
    S = State()
    S.calls = keep
    S.calls.clear()
    defaults()


class MayaError(RuntimeError):
    pass


def flags(name, given, allowed):
    unknown = set(given) - set(allowed)
    if unknown:
        raise TypeError(f"cmds.{name} has no flag {sorted(unknown)[0]}")
    S.calls.append((name, dict(given)))


# Names and paths -----------------------------------------------------------

def long_name(node):
    if node.kind not in DAG:
        return node.name
    parts = []
    while node is not None:
        parts.append(node.name)
        node = S.nodes[node.parent] if node.parent is not None else None
    return "|" + "|".join(reversed(parts))


def find(name, missing_ok=False):
    if isinstance(name, Node):
        return name
    name = str(name)
    if name.startswith("|"):
        found = [n for n in S.nodes.values() if n.kind in DAG and long_name(n) == name]
    elif "|" in name:
        found = [n for n in S.nodes.values() if n.kind in DAG and long_name(n).endswith("|" + name)]
    else:
        found = [n for n in S.nodes.values() if n.name == name]
    if len(found) == 1:
        return found[0]
    if missing_ok and not found:
        return None
    raise ValueError(f"No object matches name: {name}" if not found else f"More than one object matches name: {name}")


def shortest(node):
    """The short name if unique, else the long one, as Maya returns names."""
    if node.kind not in DAG or sum(1 for n in S.nodes.values() if n.name == node.name) == 1:
        return node.name
    return long_name(node)


def unique(name, kind="transform", parent=None, node=None):
    """Maya keeps DAG names unique among siblings and other names in the scene."""
    def taken(candidate):
        for other in S.nodes.values():
            if other is node or other.name != candidate:
                continue
            if kind not in DAG or other.kind not in DAG or other.parent == parent:
                return True
        return False
    if not taken(name):
        return name
    stem = re.sub(r"\d+$", "", name)
    number = 1
    while taken(f"{stem}{number}"):
        number += 1
    return f"{stem}{number}"


def add(kind, name, parent=None):
    node = Node(kind, unique(name, kind, parent.id if parent is not None else None),
                parent.id if parent is not None else None)
    node.id = S.next_id
    S.next_id += 1
    S.nodes[node.id] = node
    if parent is not None:
        parent.children.append(node.id)
    return node


def split_plug(plug):
    node, attr = plug.split(".", 1)
    return find(node), attr


def descendants(node):
    out = []
    for child in node.children:
        out.append(S.nodes[child])
        out.extend(descendants(S.nodes[child]))
    return out


def remove(node):
    for child in list(node.children):
        if child in S.nodes:
            remove(S.nodes[child])
    if node.parent is not None and node.parent in S.nodes:
        S.nodes[node.parent].children.remove(node.id)
    S.nodes.pop(node.id, None)


# Values and evaluation -------------------------------------------------------

def rate():
    unit = S.unit
    if unit in RATES:
        return RATES[unit]
    return float(unit[:-3])


def evaluate_curve(keys, frame):
    keys = sorted(keys)
    if frame <= keys[0][0]:
        return keys[0][1]
    if frame >= keys[-1][0]:
        return keys[-1][1]
    for (f0, v0, step), (f1, v1, _) in zip(keys, keys[1:]):
        if f0 <= frame <= f1:
            if step or f1 == f0:
                return v0 if frame < f1 else v1
            return v0 + (v1 - v0) * (frame - f0) / (f1 - f0)
    raise AssertionError


def value(node, attr, frame=None):
    attr = SHORT.get(attr, attr)
    frame = S.time if frame is None else frame
    if attr in node.curves and node.curves[attr]:
        return evaluate_curve(node.curves[attr], frame)
    if attr in node.drivers:
        kind, amplitude, speed, offset = node.drivers[attr]
        assert kind == "wave"
        return offset + amplitude * math.sin(frame * speed)
    return node.values[attr]


def local(node, frame=None):
    t = [value(node, a, frame) for a in VECTORS["translate"]]
    r = [value(node, a, frame) for a in VECTORS["rotate"]]
    s = [value(node, a, frame) for a in VECTORS["scale"]]
    return matrix_of(t, r, s)


def matrix_of(t, r, s):
    """Maya's matrix for rotate order xyz, built from rotation matrices."""
    def rx(a):
        c, s_ = math.cos(a), math.sin(a)
        return [1, 0, 0, 0, 0, c, s_, 0, 0, -s_, c, 0, 0, 0, 0, 1]

    def ry(a):
        c, s_ = math.cos(a), math.sin(a)
        return [c, 0, -s_, 0, 0, 1, 0, 0, s_, 0, c, 0, 0, 0, 0, 1]

    def rz(a):
        c, s_ = math.cos(a), math.sin(a)
        return [c, s_, 0, 0, -s_, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
    scale = [s[0], 0, 0, 0, 0, s[1], 0, 0, 0, 0, s[2], 0, 0, 0, 0, 1]
    move = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, t[0], t[1], t[2], 1]
    out = scale
    for m in (rx(math.radians(r[0])), ry(math.radians(r[1])), rz(math.radians(r[2])), move):
        out = row_multiply(out, m)
    return out


def row_multiply(a, b):
    """a times b, for row-major 4 by 4 matrices: a then b, for row vectors."""
    return [sum(a[r * 4 + k] * b[k * 4 + c] for k in range(4)) for r in range(4) for c in range(4)]


def world(node, frame=None):
    m = local(node, frame)
    if not node.values.get("inheritsTransform", True) or node.parent is None:
        return m
    return row_multiply(m, world(S.nodes[node.parent], frame))


def set_local(node, m):
    t, q, s = maths.decompose(m)
    r = maths.euler_of(q)
    for attr, v in zip(VECTORS["translate"] + VECTORS["rotate"] + VECTORS["scale"], list(t) + list(r) + list(s)):
        node.values[attr] = v


def transform_point(p, m):
    return tuple(sum(p[k] * m[k * 4 + c] for k in range(3)) + m[12 + c] for c in range(3))


# The commands ----------------------------------------------------------------

class Commands(types.ModuleType):
    def __init__(self):
        super().__init__("maya.cmds")

    def about(self, **kw):
        flags("about", kw, {"apiVersion"})
        return API_VERSION

    def currentUnit(self, query=False, **kw):
        flags("currentUnit", kw, {"linear", "angle", "time", "updateAnimation"})
        if query:
            if kw.get("time"):
                return S.unit
            if kw.get("linear"):
                return S.linear
            return S.angle
        if "linear" in kw:
            S.linear = kw["linear"]
        if "angle" in kw:
            S.angle = kw["angle"]
        if "time" in kw:
            old = rate()
            S.unit = kw["time"]
            if kw.get("updateAnimation", True):
                factor = rate() / old
                for node in S.nodes.values():
                    for keys in node.curves.values():
                        for key in keys:
                            key[0] *= factor
        return None

    def createNode(self, kind, name=None, parent=None, skipSelect=False, **kw):
        flags("createNode", kw, set())
        if kind == "timeSliderBookmark" and "timeSliderBookmark" not in S.plugins:
            raise MayaError("Unknown object type: timeSliderBookmark")
        return shortest(add(kind, name or kind + "1", find(parent) if parent else None))

    def rename(self, old, new, **kw):
        flags("rename", kw, set())
        node = find(old)
        node.name = unique(new, node.kind, node.parent, node)
        return shortest(node)

    def ls(self, *names, **kw):
        flags("ls", kw, {"type", "long"})
        if names and names[0] is not None:
            items = names[0] if isinstance(names[0], (list, tuple)) else list(names)
            nodes = []
            for item in items:
                node = find(item, missing_ok=True)
                if node is not None:
                    nodes.append(node)
        elif names:
            return []
        else:
            nodes = sorted(S.nodes.values(), key=lambda n: n.id)
        kind = kw.get("type")
        if kind is not None:
            kinds = {kind} if isinstance(kind, str) else set(kind)
            if "transform" in kinds:
                kinds.add("joint")
            if "constraint" in kinds:
                kinds |= {"parentConstraint"}
            nodes = [n for n in nodes if n.kind in kinds]
        return [long_name(n) if kw.get("long") else shortest(n) for n in nodes]

    def nodeType(self, name, **kw):
        flags("nodeType", kw, set())
        return find(name).kind

    def listRelatives(self, name, **kw):
        flags("listRelatives", kw, {"children", "shapes", "parent", "allDescendents", "fullPath", "noIntermediate"})
        node = find(name)
        if kw.get("parent"):
            return [long_name(S.nodes[node.parent])] if node.parent is not None else None
        if kw.get("allDescendents"):
            found = descendants(node)
        else:
            found = [S.nodes[c] for c in node.children]
        if kw.get("shapes"):
            found = [n for n in found if n.kind == "mesh"]
        names = [long_name(n) if kw.get("fullPath") else shortest(n) for n in found]
        return names or None

    def listHistory(self, name, **kw):
        flags("listHistory", kw, set())
        node = find(name)
        out = [shortest(node)]
        for other in S.nodes.values():
            if other.kind == "skinCluster" and other.skin["mesh"] == node.id:
                out.append(other.name)
        return out

    def listConnections(self, target, **kw):
        flags("listConnections", kw, {"source", "destination", "plugs", "type"})
        out = []
        if isinstance(target, (list, tuple)):
            for name in target:
                node = find(name)
                for attr, keys in node.curves.items():
                    if keys and (kw.get("type") != "animCurveTA" or attr.startswith("rotate")):
                        out.append(f"{node.name}_{attr}")
            return out or None
        node, attr = split_plug(target)
        if attr in node.inputs:
            out.append(S.nodes[node.inputs[attr][0]].name)
        return out or None

    def attributeQuery(self, attr, node=None, exists=False, **kw):
        flags("attributeQuery", kw, set())
        found = find(node)
        return (attr in found.user or attr in found.values or attr in BUILT_IN.get(found.kind, set())
                or SHORT.get(attr) in found.values)

    def addAttr(self, node, longName=None, dataType=None, attributeType=None, usedAsColor=False, parent=None, **kw):
        flags("addAttr", kw, set())
        found = find(node)
        if longName in found.user:
            raise MayaError(f"Found more than one attribute named {longName}")
        found.user[longName] = {"type": dataType or attributeType, "value": None, "parent": parent}

    def setAttr(self, plug, *values, type=None, **kw):
        flags("setAttr", kw, set())
        node, attr = split_plug(plug)
        if attr in node.user:
            entry = node.user[attr]
            if entry["type"] == "string":
                assert type == "string" and isinstance(values[0], str), plug
            entry["value"] = values[0]
            return
        if attr in VECTORS:
            assert type == "double3" and len(values) == 3, plug
            for name, v in zip(VECTORS[attr], values):
                assert name not in node.curves or not node.curves[name], "setting a keyed value"
                node.values[name] = float(v)
            return
        if attr in COLOURS:
            assert type == "double3" and len(values) == 3, plug
            node.values[attr] = tuple(float(v) for v in values)
            return
        attr = SHORT.get(attr, attr)
        if attr not in node.values and not attr.startswith("bindPreMatrix"):
            raise MayaError(f"No attribute {attr} on {node.kind}")
        if type == "string":
            assert isinstance(values[0], str)
        node.values[attr] = values[0] if len(values) == 1 else tuple(values)

    def getAttr(self, plug, time=None, **kw):
        flags("getAttr", kw, set())
        node, attr = split_plug(plug)
        if attr in node.user:
            entry = node.user[attr]
            return entry["value"]
        if attr == "matrix":
            return list(local(node, time))
        if attr == "worldMatrix":
            return list(world(node, time))
        if attr in VECTORS:
            return [tuple(value(node, a, time) for a in VECTORS[attr])]
        if attr in COLOURS:
            return [tuple(node.values[attr])]
        if attr == "skinningMethod":
            return node.skin["method"]
        if attr == "geomMatrix":
            return list(node.skin["geometry"])
        match = re.fullmatch(r"bindPreMatrix\[(\d+)\]", attr)
        if match:
            return list(node.skin["bind"][int(match.group(1))])
        attr = SHORT.get(attr, attr)
        return value(node, attr, time)

    def connectAttr(self, source, target, force=False, **kw):
        flags("connectAttr", kw, set())
        node, attr = split_plug(target)
        src, src_attr = split_plug(source)
        if attr in node.inputs and not force:
            raise MayaError(f"{target} is already connected")
        node.inputs[attr] = (src.id, src_attr)

    def shadingNode(self, kind, asShader=False, asTexture=False, asUtility=False, isColorManaged=False,
                    name=None, **kw):
        flags("shadingNode", kw, set())
        assert asShader or asTexture or asUtility
        return shortest(add(kind, name or kind))

    def sets(self, *items, **kw):
        flags("sets", kw, {"renderable", "noSurfaceShader", "empty", "name", "edit", "forceElement"})
        if kw.get("empty"):
            return add("shadingEngine", kw.get("name") or "set").name
        assert kw.get("edit") and kw.get("forceElement")
        group = find(kw["forceElement"])
        for item in items:
            match = re.fullmatch(r"(.+)\.f\[(\d+):(\d+)\]", item)
            shape = find(match.group(1))
            for face in range(int(match.group(2)), int(match.group(3)) + 1):
                assert face < len(shape.mesh["counts"])
                shape.mesh["groups"][face] = group.id
        return None

    def xform(self, name, query=False, worldSpace=False, objectSpace=False, matrix=None, **kw):
        flags("xform", kw, set())
        node = find(name)
        if query:
            assert matrix and objectSpace
            return list(local(node))
        assert matrix is not None and len(matrix) == 16
        if worldSpace and node.parent is not None and node.values.get("inheritsTransform", True):
            parent = maths.inverse(world(S.nodes[node.parent]))
            set_local(node, maths.multiply(matrix, parent))
        else:
            set_local(node, matrix)
        return None

    def skinCluster(self, *items, **kw):
        if kw.get("query"):
            flags("skinCluster", kw, {"query", "influence", "geometry"})
            cluster = find(items[0])
            if kw.get("influence"):
                return [shortest(S.nodes[b]) for b in cluster.skin["bones"]]
            return [shortest(S.nodes[cluster.skin["mesh"]])]
        flags("skinCluster", kw, {"toSelectedBones", "bindMethod", "skinMethod", "normalizeWeights",
                                  "maximumInfluences", "obeyMaxInfluences", "removeUnusedInfluence", "name"})
        objects = list(items[0]) if len(items) == 1 and isinstance(items[0], (list, tuple)) else list(items)
        geometry = find(objects[-1])
        shapes = [S.nodes[c] for c in geometry.children if S.nodes[c].kind == "mesh"]
        assert len(shapes) == 1
        bones = [find(b) for b in objects[:-1]]
        assert all(b.kind == "joint" for b in bones)
        cluster = add("skinCluster", kw.get("name") or "skinCluster1")
        mesh = shapes[0]
        count = len(mesh.mesh["points"])
        cluster.skin = {"mesh": mesh.id, "bones": [b.id for b in bones],
                        "bind": [maths.inverse(world(b)) for b in bones],
                        "geometry": world(geometry), "method": 0,
                        "weights": [[1.0] + [0.0] * (len(bones) - 1) for _ in range(count)]}
        return [cluster.name]

    def skinPercent(self, cluster, shape, **kw):
        flags("skinPercent", kw, {"pruneWeights", "normalize"})
        node = find(cluster)
        least = kw.get("pruneWeights", 0)
        for row in node.skin["weights"]:
            for j, w in enumerate(row):
                if w < least:
                    row[j] = 0.0
            total = sum(row)
            if kw.get("normalize") and total > 0:
                row[:] = [w / total for w in row]

    def playbackOptions(self, query=False, **kw):
        flags("playbackOptions", kw, {"minTime", "maxTime", "animationStartTime", "animationEndTime"})
        if query:
            key = next(k for k in kw if kw[k])
            return S.playback[key]
        for key, v in kw.items():
            S.playback[key] = float(v)
        return None

    def pluginInfo(self, name, query=False, loaded=False, **kw):
        flags("pluginInfo", kw, set())
        return name in S.plugins

    def loadPlugin(self, name, quiet=False, **kw):
        flags("loadPlugin", kw, set())
        if not S.can_bookmark:
            raise MayaError(f"Plug-in, \"{name}\", was not found")
        S.plugins.add(name)

    def keyframe(self, name, query=False, attribute=(), time=(None, None), **kw):
        flags("keyframe", kw, {"keyframeCount", "timeChange"})
        node = find(name)
        found = []
        for attr in attribute:
            for frame, _, _ in node.curves.get(SHORT.get(attr, attr), []):
                if time[0] - 1e-6 <= frame <= time[1] + 1e-6:
                    found.append(frame)
        if kw.get("keyframeCount"):
            return len(found)
        return found or None

    def keyTangent(self, name, query=False, attribute=(), time=(None, None), outTangentType=False, **kw):
        flags("keyTangent", kw, set())
        node = find(name)
        out = []
        for attr in attribute:
            for frame, _, step in node.curves.get(SHORT.get(attr, attr), []):
                if time[0] - 1e-6 <= frame <= time[1] + 1e-6:
                    out.append("step" if step else "linear")
        return out or None

    def currentTime(self, *args, query=False, update=False, **kw):
        flags("currentTime", kw, set())
        if query:
            return S.time
        S.time = float(args[0])
        return S.time

    def bakeResults(self, nodes, **kw):
        flags("bakeResults", kw, {"simulation", "time", "sampleBy", "disableImplicitControl", "preserveOutsideKeys",
                                  "sparseAnimCurveBake", "minimizeRotation", "attribute"})
        start, end = kw["time"]
        for name in nodes:
            node = find(name)
            baked = {}
            for attr in kw["attribute"]:
                attr = SHORT.get(attr, attr)
                keys = [[float(f), value(node, attr, f), False] for f in range(int(start), int(end) + 1)]
                baked[attr] = keys
            for attr, keys in baked.items():
                kept = [k for k in node.curves.get(attr, []) if not start - 1e-6 <= k[0] <= end + 1e-6]
                node.curves[attr] = sorted(kept + keys) if kw.get("preserveOutsideKeys") else keys
            if kw.get("disableImplicitControl"):
                node.drivers = {}

    def filterCurve(self, curves, filter=None, **kw):
        flags("filterCurve", kw, set())
        assert filter == "euler"

    def delete(self, names, **kw):
        flags("delete", kw, set())
        for name in names if isinstance(names, (list, tuple)) else [names]:
            node = find(name, missing_ok=True)
            if node is not None:
                remove(node)

    def polyMergeVertex(self, shape, distance=0.0, alwaysMergeTwoVertices=False, constructionHistory=True, **kw):
        flags("polyMergeVertex", kw, set())
        mesh = find(shape).mesh
        points = mesh["points"]
        target = []
        for i, p in enumerate(points):
            for j in range(i):
                if target[j] == j and math.dist(p, points[j]) <= distance:
                    target.append(j)
                    break
            else:
                target.append(i)
        used = sorted(set(target))
        new = {old: n for n, old in enumerate(used)}
        counts, connects, corners_kept, groups = [], [], [], []
        at = 0
        for face, count in enumerate(mesh["counts"]):
            corner_ids = list(range(at, at + count))
            vertices = [new[target[mesh["connects"][c]]] for c in corner_ids]
            at += count
            if len(set(vertices)) < 3:
                continue
            counts.append(3)
            connects.extend(vertices)
            corners_kept.extend(corner_ids)
            groups.append(mesh["groups"][face])
        mesh["points"] = [points[i] for i in used]
        mesh["counts"], mesh["connects"], mesh["groups"] = counts, connects, groups
        for key in ("uv_ids", "normals"):
            if mesh.get(key) is not None:
                mesh[key] = [mesh[key][c] for c in corners_kept]
        for name in list(mesh["colors"]):
            mesh["colors"][name] = [mesh["colors"][name][c] for c in corners_kept]

    def polyEvaluate(self, shape, vertex=False, **kw):
        flags("polyEvaluate", kw, set())
        return len(find(shape).mesh["points"])

    def file(self, *args, **kw):
        flags("file", kw, {"new", "force", "open", "executeScriptNodes", "rename", "save", "type", "query",
                           "sceneName"})
        if kw.get("query"):
            return S.scene_name
        if kw.get("new"):
            keep = (S.calls, S.messages, S.callbacks, S.deferred, S.initialized, S.plugins, S.can_bookmark,
                    S.refuse_weld)
            fresh = State()
            (fresh.calls, fresh.messages, fresh.callbacks, fresh.deferred, fresh.initialized, fresh.plugins,
             fresh.can_bookmark, fresh.refuse_weld) = keep
            S.__dict__.update(fresh.__dict__)
            defaults()
            return None
        if "rename" in kw:
            S.scene_name = kw["rename"]
            return None
        if kw.get("save"):
            assert kw.get("type") == "mayaAscii"
            if not all(callback(None) for kind, callback in list(S.callbacks) if kind == "before-save-check"):
                raise RuntimeError("The save was stopped.")
            saved = {k: getattr(S, k) for k in ("nodes", "next_id", "time", "unit", "playback")}
            with open(S.scene_name, "wb") as out:
                out.write(b"//Maya ASCII stand-in\n" + pickle.dumps(saved))
            for kind, callback in list(S.callbacks):
                if kind == "after-save":
                    callback(None)
            return S.scene_name
        if kw.get("open"):
            assert kw.get("executeScriptNodes") is False, "a file must open without its script nodes"
            with open(args[0], "rb") as source:
                data = source.read()
            head = b"//Maya ASCII stand-in\n"
            assert data.startswith(head)
            saved = pickle.loads(data[len(head):])
            S.__dict__.update(saved)
            S.scene_name = args[0]
            for kind, callback in list(S.callbacks):
                if kind == "after-open":
                    callback(None)
            return args[0]
        raise TypeError("file: nothing to do")

    def inViewMessage(self, **kw):
        flags("inViewMessage", kw, {"assistMessage", "position", "fade", "fadeStayTime"})
        S.messages.append(kw["assistMessage"])


# OpenMaya ---------------------------------------------------------------------

class MObject:
    def __init__(self, node):
        self.node = node


class MDagPath:
    def __init__(self, node):
        self.node = node

    def fullPathName(self):
        return long_name(self.node)


class MSelectionList:
    def __init__(self):
        self.items = []

    def add(self, name):
        self.items.append(find(name))

    def getDependNode(self, index):
        return MObject(self.items[index])

    def getDagPath(self, index):
        return MDagPath(self.items[index])


class MPoint(tuple):
    def __new__(cls, x=0.0, y=0.0, z=0.0, w=1.0):
        return super().__new__(cls, (float(x), float(y), float(z)))

    x = property(lambda self: self[0])
    y = property(lambda self: self[1])
    z = property(lambda self: self[2])


class MVector(tuple):
    def __new__(cls, x=0.0, y=0.0, z=0.0):
        return super().__new__(cls, (float(x), float(y), float(z)))


class MColor(tuple):
    def __new__(cls, values=(0.0, 0.0, 0.0, 1.0)):
        values = tuple(float(v) for v in values)
        return super().__new__(cls, values if len(values) == 4 else values + (1.0,))


def array(name):
    return type(name, (list,), {})


MPointArray = array("MPointArray")
MFloatArray = array("MFloatArray")
MIntArray = array("MIntArray")
MVectorArray = array("MVectorArray")
MColorArray = array("MColorArray")
MDoubleArray = array("MDoubleArray")
MTimeArray = array("MTimeArray")


class MTime:
    def __init__(self, value, unit=None):
        self.value = float(value)

    @staticmethod
    def uiUnit():
        return "ui"


class MSpace:
    kObject = "object"
    kWorld = "world"


class MFn:
    kMeshVertComponent = "vertices"


class MFnSingleIndexedComponent:
    def __init__(self):
        self.elements = []

    def create(self, kind):
        assert kind == MFn.kMeshVertComponent
        return self

    def addElements(self, elements):
        self.elements.extend(elements)


class Plug:
    def __init__(self, node, attr):
        self.node, self.attr = node, attr


class MFnDependencyNode:
    def __init__(self, obj):
        self.node = obj.node

    def name(self):
        return self.node.name

    def findPlug(self, attr, wanted_networked):
        assert attr in SHORT or attr in self.node.values, attr
        return Plug(self.node, SHORT.get(attr, attr))


class MFnMesh:
    def __init__(self, path=None):
        self.node = path.node if path is not None else None

    def create(self, points, counts, connects, parent=None):
        if len(points) < S.refuse_weld:
            raise RuntimeError("(kFailure): Unexpected Internal Failure")
        assert len(connects) == sum(counts) and all(0 <= c < len(points) for c in connects)
        for k in range(0, len(connects), 3):
            assert len(set(connects[k:k + 3])) == 3, "Maya refuses a face that uses one point twice"
        holder = parent.node
        shape = add("mesh", holder.name + "ShapeOrig", holder)
        shape.mesh = {"points": [tuple(p) for p in points], "counts": list(counts), "connects": list(connects),
                      "us": [], "vs": [], "uv_ids": None, "normals": None, "colors": {}, "current": None,
                      "groups": [None] * len(counts)}
        self.node = shape
        return MObject(shape)

    def fullPathName(self):
        return long_name(self.node)

    @property
    def data(self):
        return self.node.mesh

    def setUVs(self, us, vs):
        self.data["us"], self.data["vs"] = list(us), list(vs)

    def assignUVs(self, counts, ids):
        assert list(counts) == self.data["counts"] and len(ids) == len(self.data["connects"])
        assert all(0 <= i < len(self.data["us"]) for i in ids)
        self.data["uv_ids"] = list(ids)

    def setFaceVertexNormals(self, normals, faces, vertices, space=MSpace.kObject):
        assert len(normals) == len(faces) == len(vertices) == len(self.data["connects"])
        assert list(vertices) == self.data["connects"]
        self.data["normals"] = [tuple(n) for n in normals]

    def createColorSet(self, name, clamped):
        self.data["colors"][name] = None
        return name

    def setCurrentColorSetName(self, name):
        self.data["current"] = name

    def setFaceVertexColors(self, colors, faces, vertices):
        assert len(colors) == len(self.data["connects"]) and list(vertices) == self.data["connects"]
        self.data["colors"][self.data["current"]] = [tuple(c) for c in colors]

    @property
    def numVertices(self):
        return len(self.data["points"])

    @property
    def numColorSets(self):
        return len([c for c in self.data["colors"].values() if c is not None])

    def currentColorSetName(self):
        return self.data["current"]

    def getPoints(self, space):
        points = self.data["points"]
        cluster = self.cluster()
        if cluster is None:
            return [MPoint(*p) for p in points]
        return [MPoint(*transform_point(p, m)) for p, m in zip(points, self.skinned(cluster))]

    def cluster(self):
        return next((n for n in S.nodes.values() if n.kind == "skinCluster" and n.skin["mesh"] == self.node.id),
                    None)

    def skinned(self, cluster):
        """Each vertex's skin, as Maya's classic linear skin works it out, in the mesh's own space."""
        skin = cluster.skin
        unplaced = maths.inverse(skin["geometry"])
        moves = [row_multiply(row_multiply(skin["geometry"], b), world(S.nodes[j]))
                 for b, j in zip(skin["bind"], skin["bones"])]
        out = []
        for row in skin["weights"]:
            total = [0.0] * 16
            for w, m in zip(row, moves):
                if w:
                    total = [a + w * b for a, b in zip(total, m)]
            out.append(row_multiply(total, unplaced))
        return out

    def getNormals(self, space):
        normals = self.data["normals"]
        if normals is None:
            return [MVector(0, 1, 0)]
        cluster = self.cluster()
        if cluster is None:
            return [MVector(*n) for n in normals]
        # Normals belong to corners here: each is turned by its vertex's skin.
        skins = self.skinned(cluster)
        out = []
        for corner, n in enumerate(normals):
            m = maths.inverse(skins[self.data["connects"][corner]])
            turned = [sum(n[k] * m[c * 4 + k] for k in range(3)) for c in range(3)]
            length = sum(c * c for c in turned) ** 0.5
            out.append(MVector(*(c / length for c in turned)))
        return out

    def getNormalIds(self):
        if self.data["normals"] is None:
            return self.data["counts"], [0] * len(self.data["connects"])
        return self.data["counts"], list(range(len(self.data["connects"])))

    def getVertices(self):
        return list(self.data["counts"]), list(self.data["connects"])

    def getTriangleOffsets(self):
        return [1] * len(self.data["counts"]), list(range(len(self.data["connects"])))

    def numUVs(self, uv_set=""):
        return len(self.data["us"])

    def getUVs(self):
        return list(self.data["us"]), list(self.data["vs"])

    def getAssignedUVs(self):
        return list(self.data["counts"]), list(self.data["uv_ids"] or [])

    def getFaceVertexColors(self, name):
        return [MColor(c) for c in self.data["colors"][name]]

    def getConnectedShaders(self, instance):
        groups = []
        indices = []
        for group in self.data["groups"]:
            if group is None:
                indices.append(-1)
                continue
            if group not in groups:
                groups.append(group)
            indices.append(groups.index(group))
        return [MObject(S.nodes[g]) for g in groups], indices


class MGlobal:
    @staticmethod
    def displayWarning(message):
        S.messages.append("warning: " + message)


class MSceneMessage:
    kAfterSave = "after-save"
    kAfterOpen = "after-open"
    kBeforeSaveCheck = "before-save-check"

    @staticmethod
    def addCallback(kind, callback):
        assert not kind.endswith("-check"), "Maya takes a check only through addCheckCallback"
        S.callbacks.append((kind, callback))
        return len(S.callbacks)

    @staticmethod
    def addCheckCallback(kind, callback):
        assert kind.endswith("-check")
        S.callbacks.append((kind, callback))
        return len(S.callbacks)


# OpenMayaAnim -------------------------------------------------------------------

class MFnSkinCluster:
    def __init__(self, obj):
        self.node = obj.node
        assert self.node.kind == "skinCluster"

    def influenceObjects(self):
        return [MDagPath(S.nodes[b]) for b in self.node.skin["bones"]]

    def indexForInfluenceObject(self, path):
        return self.node.skin["bones"].index(path.node.id)

    def setWeights(self, path, components, influences, weights, normalize):
        width = len(influences)
        assert list(influences) == list(range(len(self.node.skin["bones"])))
        rows = [list(weights[v * width:(v + 1) * width]) for v in components.elements]
        assert len(rows) == len(self.node.skin["weights"])
        self.node.skin["weights"] = rows

    def getWeights(self, path, components):
        width = len(self.node.skin["bones"])
        flat = [w for v in components.elements for w in self.node.skin["weights"][v]]
        return flat, width


class MFnAnimCurve:
    kAnimCurveTL = "TL"
    kAnimCurveTA = "TA"
    kAnimCurveTU = "TU"
    kTangentLinear = "linear"
    kTangentStep = "step"

    def create(self, plug, kind):
        self.node, self.attr, self.kind = plug.node, plug.attr, kind
        expected = {"t": "TL", "r": "TA", "s": "TU"}[self.attr[0]]
        assert kind == expected, (self.attr, kind)
        self.node.curves[self.attr] = []
        return MObject(self.node)

    def addKeys(self, times, values, tangent_in, tangent_out, keep_existing):
        assert len(times) == len(values)
        for t, v in zip(times, values):
            v = math.degrees(v) if self.kind == "TA" else v
            keys = [k for k in self.node.curves[self.attr] if abs(k[0] - t.value) > 1e-9]
            keys.append([t.value, v, tangent_out == "step"])
            self.node.curves[self.attr] = sorted(keys)


# Installing ---------------------------------------------------------------------

def install():
    maya = types.ModuleType("maya")
    maya.__path__ = []
    cmds = Commands()
    api = types.ModuleType("maya.api")
    api.__path__ = []
    om = types.ModuleType("maya.api.OpenMaya")
    for name in ("MSelectionList", "MPoint", "MVector", "MColor", "MPointArray", "MFloatArray", "MIntArray",
                 "MVectorArray", "MColorArray", "MDoubleArray", "MTimeArray", "MTime", "MSpace", "MFn",
                 "MFnSingleIndexedComponent", "MFnDependencyNode", "MFnMesh", "MGlobal", "MSceneMessage",
                 "MObject", "MDagPath"):
        setattr(om, name, globals()[name])
    oma = types.ModuleType("maya.api.OpenMayaAnim")
    oma.MFnSkinCluster = MFnSkinCluster
    oma.MFnAnimCurve = MFnAnimCurve
    standalone = types.ModuleType("maya.standalone")

    def initialize(name="python"):
        S.initialized = True

    def uninitialize():
        S.initialized = False
    standalone.initialize, standalone.uninitialize = initialize, uninitialize
    utils = types.ModuleType("maya.utils")
    utils.executeDeferred = lambda fn: S.deferred.append(fn)
    maya.cmds, maya.api, maya.standalone, maya.utils = cmds, api, standalone, utils
    api.OpenMaya, api.OpenMayaAnim = om, oma
    sys.modules.update({"maya": maya, "maya.cmds": cmds, "maya.api": api, "maya.api.OpenMaya": om,
                        "maya.api.OpenMayaAnim": oma, "maya.standalone": standalone, "maya.utils": utils})
    return cmds


def state():
    return S
