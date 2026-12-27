# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""Read a character's GLB and write it back wearing new clothes, in plain Python.

Marvelous Designer reads and writes OBJ, not GLB, so the bridge carries
this small reader and writer, written from scratch by Cashel against the
public glTF 2.0 specification. Only what clothes need is read: the
character's body as it stands at rest, and its skin. Writing keeps every
other part of the file as it was, takes off the clothes an earlier send
put on, and adds the new ones, skinned to the character's own bones.
"""

import json
import math
import struct

from cashel_job import Problem, checked, require

MOST_JSON = 64 * 1024 * 1024
MOST_BYTES = 512 * 1024 * 1024
MOST_VALUES = 16 * 1024 * 1024
# A body is worked through point by point in Python, so these are far above
# any character in a game and stop one made to fill the memory.
MOST_POINTS = 1024 * 1024
MOST_TRIANGLES = 1024 * 1024
TOO_BIG = ("This character's body has more than a million points or triangles, which is too many to dress. "
           "Use a version with fewer.")
CLOTHES = "cashel_clothes"
DAMAGED = "The character's GLB is damaged or not one the bridge can read. Export it again from the program that made it."
COMPONENTS = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
NORMALISED = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}
IDENTITY = (1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)


def damaged(condition):
    require(condition, DAMAGED)


def whole(value, least=0, most=None):
    return type(value) is int and value >= least and (most is None or value <= most)


# Matrices are 16 numbers in glTF's column-major order: element (row r,
# column c) is m[c * 4 + r].

def multiply(a, b):
    return tuple(sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4)) for c in range(4) for r in range(4))


def from_parts(t, q, s):
    x, y, z, w = q
    length = math.sqrt(x * x + y * y + z * z + w * w)
    damaged(length > 1e-12)
    x, y, z, w = x / length, y / length, z / length, w / length
    rotation = (
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y),
    )
    return (rotation[0] * s[0], rotation[1] * s[0], rotation[2] * s[0], 0.0,
            rotation[3] * s[1], rotation[4] * s[1], rotation[5] * s[1], 0.0,
            rotation[6] * s[2], rotation[7] * s[2], rotation[8] * s[2], 0.0,
            t[0], t[1], t[2], 1.0)


def invert(m):
    """The inverse of an affine matrix, or None when it has none."""
    a, b, c = m[0], m[4], m[8]
    d, e, f = m[1], m[5], m[9]
    g, h, i = m[2], m[6], m[10]
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    if not math.isfinite(det) or abs(det) < 1e-12:
        return None
    r = ((e * i - f * h) / det, (c * h - b * i) / det, (b * f - c * e) / det,
         (f * g - d * i) / det, (a * i - c * g) / det, (c * d - a * f) / det,
         (d * h - e * g) / det, (b * g - a * h) / det, (a * e - b * d) / det)
    tx, ty, tz = m[12], m[13], m[14]
    return (r[0], r[3], r[6], 0.0, r[1], r[4], r[7], 0.0, r[2], r[5], r[8], 0.0,
            -(r[0] * tx + r[1] * ty + r[2] * tz),
            -(r[3] * tx + r[4] * ty + r[5] * tz),
            -(r[6] * tx + r[7] * ty + r[8] * tz), 1.0)


def point(m, p):
    x, y, z = p
    return (m[0] * x + m[4] * y + m[8] * z + m[12],
            m[1] * x + m[5] * y + m[9] * z + m[13],
            m[2] * x + m[6] * y + m[10] * z + m[14])


def direction(m, v):
    x, y, z = v
    out = (m[0] * x + m[4] * y + m[8] * z, m[1] * x + m[5] * y + m[9] * z, m[2] * x + m[6] * y + m[10] * z)
    length = math.sqrt(out[0] ** 2 + out[1] ** 2 + out[2] ** 2)
    return (0.0, 1.0, 0.0) if length < 1e-12 else (out[0] / length, out[1] / length, out[2] / length)


def blend(pairs):
    """The sum of weight * matrix over (matrix, weight) pairs."""
    out = [0.0] * 16
    for matrix, weight in pairs:
        for n in range(16):
            out[n] += matrix[n] * weight
    return tuple(out)


class Model:
    """A GLB's JSON document and its one binary chunk."""

    def __init__(self, document, binary):
        self.doc = document
        self.bin = binary

    def list(self, key):
        value = self.doc.get(key, [])
        damaged(isinstance(value, list) and all(isinstance(item, dict) for item in value))
        return value

    def item(self, key, index):
        items = self.list(key)
        damaged(whole(index, 0, len(items) - 1))
        return items[index]

    def view(self, index):
        view = self.item("bufferViews", index)
        damaged(view.get("buffer", 0) == 0)
        start = view.get("byteOffset", 0)
        length = view.get("byteLength")
        damaged(whole(start) and whole(length, 1) and start + length <= len(self.bin))
        return view, start, length

    def count(self, index):
        """How many values the accessor holds, without reading them."""
        count = self.item("accessors", index).get("count")
        damaged(whole(count, 1))
        return count

    def accessor(self, index):
        """The accessor's values as tuples of numbers."""
        accessor = self.item("accessors", index)
        require("sparse" not in accessor, "This character uses sparse accessors, which the bridge can't read yet.")
        kind, width = accessor.get("componentType"), WIDTHS.get(accessor.get("type"))
        count = accessor.get("count")
        damaged(kind in COMPONENTS and width and whole(count, 1) and count * width <= MOST_VALUES)
        letter, size = COMPONENTS[kind]
        view, start, length = self.view(accessor.get("bufferView"))
        offset = accessor.get("byteOffset", 0)
        stride = view.get("byteStride", width * size)
        damaged(whole(offset) and whole(stride, width * size, 252) and stride % size == 0)
        damaged(offset + stride * (count - 1) + width * size <= length)
        shape = struct.Struct("<" + letter * width)
        base = start + offset
        values = [shape.unpack_from(self.bin, base + n * stride) for n in range(count)]
        if accessor.get("normalized") and kind in NORMALISED:
            scale = NORMALISED[kind]
            values = [tuple(max(v / scale, -1.0) for v in value) for value in values]
        if kind == 5126:
            damaged(all(math.isfinite(v) for value in values for v in value))
        return values


def load(path):
    """Read a self-contained GLB: its buffer and pictures inside it."""
    with open(checked(path), "rb") as file:
        data = file.read(MOST_BYTES + 1)
    require(len(data) <= MOST_BYTES, "The character's GLB is larger than 512 MB, which is too big to dress.")
    damaged(len(data) >= 20)
    magic, version, size = struct.unpack_from("<4sII", data, 0)
    damaged(magic == b"glTF" and version == 2 and size == len(data))
    length, kind = struct.unpack_from("<I4s", data, 12)
    damaged(kind == b"JSON" and 0 < length <= min(MOST_JSON, size - 20))
    try:
        document = json.loads(data[20:20 + length].decode("utf-8"))
    except ValueError:
        damaged(False)
    damaged(isinstance(document, dict))
    binary = b""
    at = 20 + length + (-length % 4)
    if at + 8 <= size:
        chunk, kind = struct.unpack_from("<I4s", data, at)
        damaged(kind == b"BIN\x00" and at + 8 + chunk <= size)
        binary = data[at + 8:at + 8 + chunk]
    model = Model(document, binary)
    message = "Use a self-contained GLB with its buffers and textures embedded."
    buffers = model.list("buffers")
    require(len(buffers) <= 1 and all("uri" not in buffer for buffer in buffers), message)
    require(all("uri" not in image for image in model.list("images")), message)
    if buffers:
        damaged(whole(buffers[0].get("byteLength"), 0, len(binary)))
    return model


def node_matrix(node):
    if "matrix" in node:
        matrix = node["matrix"]
        damaged(isinstance(matrix, list) and len(matrix) == 16
                and all(type(v) in (int, float) and math.isfinite(v) for v in matrix))
        return tuple(float(v) for v in matrix)
    parts = []
    for key, default in (("translation", (0.0, 0.0, 0.0)), ("rotation", (0.0, 0.0, 0.0, 1.0)), ("scale", (1.0, 1.0, 1.0))):
        value = node.get(key, default)
        damaged(isinstance(value, (list, tuple)) and len(value) == len(default)
                and all(type(v) in (int, float) and math.isfinite(v) for v in value))
        parts.append(tuple(float(v) for v in value))
    return from_parts(*parts)


def parents(model):
    """Each node's parent, by node index."""
    nodes = model.list("nodes")
    parent = {}
    for index, node in enumerate(nodes):
        children = node.get("children", [])
        damaged(isinstance(children, list))
        for child in children:
            damaged(whole(child, 0, len(nodes) - 1) and child not in parent and child != index)
            parent[child] = index
    return parent


def worlds(model):
    """Each node's place in the world at rest, by node index."""
    nodes = model.list("nodes")
    parent = parents(model)
    out = {}
    for index in range(len(nodes)):
        chain = []
        at = index
        while at is not None and at not in out:
            damaged(len(chain) <= len(nodes))
            chain.append(at)
            at = parent.get(at)
        above = out[at] if at is not None else IDENTITY
        for node in reversed(chain):
            above = multiply(above, node_matrix(nodes[node]))
            out[node] = above
    return out


def is_clothes(item):
    extras = item.get("extras")
    return isinstance(extras, dict) and extras.get(CLOTHES) is True


def joint_matrices(model, skin_index, world):
    skin = model.item("skins", skin_index)
    joints = skin.get("joints")
    damaged(isinstance(joints, list) and joints and all(whole(j, 0, len(model.list("nodes")) - 1) for j in joints))
    if "inverseBindMatrices" in skin:
        binds = model.accessor(skin["inverseBindMatrices"])
        damaged(len(binds) >= len(joints) and all(len(m) == 16 for m in binds))
    else:
        binds = [IDENTITY] * len(joints)
    return [multiply(world[joint], tuple(binds[n])) for n, joint in enumerate(joints)]


class Body:
    """The character's surface at rest: points, triangles and what moves each point."""

    def __init__(self):
        self.points = []
        self.triangles = []
        self.influences = []  # per point: [(joint in the chosen skin, weight), ...]
        self.skin = None
        self.joints = []  # the chosen skin's joint matrices at rest


def body(model):
    """The body Marvelous Designer dresses: every mesh but earlier clothes.

    Clothes follow one skin. A character with several skins is dressed on
    the one with the most mesh parts. Meshes on another skin, and rigid
    parts hung under a bone, pass on the nearest bone of that skin above
    them.
    """
    world = worlds(model)
    meshes = model.list("meshes")
    found = []
    for index, node in enumerate(model.list("nodes")):
        if "mesh" not in node or is_clothes(node):
            continue
        mesh = model.item("meshes", node["mesh"])
        if is_clothes(mesh):
            continue
        primitives = mesh.get("primitives")
        damaged(isinstance(primitives, list) and len(meshes) > 0)
        found.append((index, node, primitives))
    count = {}
    for _, node, primitives in found:
        if "skin" in node:
            count[node["skin"]] = count.get(node["skin"], 0) + len(primitives)
    out = Body()
    follow = {}
    if count:
        out.skin = max(sorted(count), key=lambda skin: count[skin])
        out.joints = joint_matrices(model, out.skin, world)
        joint_nodes = model.item("skins", out.skin)["joints"]
        place = {node: n for n, node in enumerate(joint_nodes)}
        parent = parents(model)
        nearest = dict(place)

        def nearest_joint(node):
            # A part on no bone of the chosen skin (a helmet under the head,
            # a mesh on another skin) moves with the nearest bone above it.
            passed = set()
            while node is not None and node not in nearest and node not in passed:
                passed.add(node)
                node = parent.get(node)
            joint = nearest.get(node)
            nearest.update((below, joint) for below in passed)
            return joint
        follow = nearest_joint
    cache = {}
    skins = {}
    for index, node, primitives in found:
        skinned = node.get("skin")
        own = skinned is not None and skinned == out.skin
        matrices = mapping = None
        if own:
            matrices = out.joints
        elif skinned is not None:
            if skinned not in skins:
                other = joint_matrices(model, skinned, world)
                skins[skinned] = (other, [follow(joint) for joint in model.item("skins", skinned)["joints"]]
                                  if follow else None)
            matrices, mapping = skins[skinned]
        rigid = [(follow(index), 1.0)] if follow and follow(index) is not None else []
        for primitive in primitives:
            damaged(isinstance(primitive, dict) and isinstance(primitive.get("attributes"), dict))
            if primitive.get("mode", 4) != 4:
                continue
            attributes = primitive["attributes"]
            damaged("POSITION" in attributes)
            # Counted before anything is read: many parts can share one long list.
            points = model.count(attributes["POSITION"])
            corners = model.count(primitive["indices"]) if "indices" in primitive else points
            require(len(out.points) + points <= MOST_POINTS and
                    len(out.triangles) + corners // 3 <= MOST_TRIANGLES, TOO_BIG)
            key = ("a", attributes["POSITION"])
            if key not in cache:
                cache[key] = model.accessor(attributes["POSITION"])
            positions = cache[key]
            if "indices" in primitive:
                indices = [i[0] for i in model.accessor(primitive["indices"])]
                damaged(len(indices) % 3 == 0 and all(i < len(positions) for i in indices))
            else:
                indices = list(range(len(positions) - len(positions) % 3))
            base = len(out.points)
            if matrices is not None:
                damaged("JOINTS_0" in attributes and "WEIGHTS_0" in attributes)
                damaged(model.count(attributes["JOINTS_0"]) == model.count(attributes["WEIGHTS_0"]) == points)
                joints = model.accessor(attributes["JOINTS_0"])
                weights = model.accessor(attributes["WEIGHTS_0"])
                damaged(len(joints) == len(positions) == len(weights))
                for p, j, w in zip(positions, joints, weights):
                    damaged(all(whole(int(n), 0, len(matrices) - 1) for n in j))
                    pairs = [(int(n), float(v)) for n, v in zip(j, w) if v > 0]
                    total = sum(v for _, v in pairs)
                    pairs = [(n, v / total) for n, v in pairs] if total > 1e-9 else [(0, 1.0)]
                    out.points.append(point(blend((matrices[n], v) for n, v in pairs), p))
                    if own:
                        out.influences.append(pairs)
                    elif follow:
                        moved = {}
                        for n, v in pairs:
                            if mapping[n] is not None:
                                moved[mapping[n]] = moved.get(mapping[n], 0.0) + v
                        out.influences.append(sorted(moved.items()))
                    else:
                        out.influences.append([])
            else:
                matrix = world[index]
                for p in positions:
                    out.points.append(point(matrix, p))
                    out.influences.append(rigid)
            out.triangles.extend(
                (base + indices[n], base + indices[n + 1], base + indices[n + 2])
                for n in range(0, len(indices), 3))
    require(out.triangles, "This model has no triangles to dress. Choose a character with a body.")
    return out


def bounds(points):
    lows = [min(p[n] for p in points) for n in range(3)]
    highs = [max(p[n] for p in points) for n in range(3)]
    return lows, highs


# Writing.

def walk(value, visit):
    """Call visit on every dict inside value, depth first."""
    if isinstance(value, dict):
        visit(value)
        for item in value.values():
            walk(item, visit)
    elif isinstance(value, list):
        for item in value:
            walk(item, visit)


def texture_infos(material):
    """Every texture reference in a material, its extensions too."""
    found = []

    def visit(item):
        for key, value in item.items():
            if key.endswith("Texture") and isinstance(value, dict) and "index" in value:
                found.append(value)
    walk(material, visit)
    return found


# What a send adds, in the order it adds it. Every item carries
# extras.cashel_clothes and sits after the person's own, so taking it off
# again cuts each list short and moves no index the rest of the file,
# its extensions included, points at.
OURS = ("nodes", "meshes", "materials", "textures", "images", "samplers", "accessors", "bufferViews")
CHANGED = ("The clothes from an earlier send were changed outside the bridge. "
           "Undo them in Studio, or start from the character without them, then dress it again.")


def ours(item):
    return isinstance(item, dict) and isinstance(item.get("extras"), dict) and item["extras"].get(CLOTHES) is True


def undress(model):
    """Take off the clothes an earlier send put on, leaving the rest as it was."""
    doc = model.doc
    cut = {}
    for key in OURS:
        items = model.list(key)
        count = len(items)
        while count and ours(items[count - 1]):
            count -= 1
        require(not any(ours(item) for item in items[:count]), CHANGED)
        cut[key] = count
    if all(cut[key] == len(model.list(key)) for key in OURS):
        return

    def inside(key, index):
        return not whole(index) or index < cut[key]

    kept_nodes = model.list("nodes")[:cut["nodes"]]
    for node in kept_nodes:
        require(all(inside("nodes", n) for n in node.get("children", [])), CHANGED)
        require(inside("meshes", node.get("mesh")), CHANGED)
    for skin in model.list("skins"):
        require(all(inside("nodes", n) for n in skin.get("joints", [])) and inside("nodes", skin.get("skeleton"))
                and inside("accessors", skin.get("inverseBindMatrices")), CHANGED)
    for animation in model.list("animations"):
        for channel in animation.get("channels", []):
            require(inside("nodes", channel.get("target", {}).get("node")), CHANGED)
        for sampler in animation.get("samplers", []):
            require(inside("accessors", sampler.get("input")) and inside("accessors", sampler.get("output")), CHANGED)
    for mesh in model.list("meshes")[:cut["meshes"]]:
        for primitive in mesh.get("primitives", []):
            references = list(primitive.get("attributes", {}).values()) + [primitive.get("indices")]
            for target in primitive.get("targets", []):
                references.extend(target.values())
            require(all(inside("accessors", n) for n in references) and inside("materials", primitive.get("material")),
                    CHANGED)
    for material in model.list("materials")[:cut["materials"]]:
        require(all(inside("textures", info.get("index")) for info in texture_infos(material)), CHANGED)
    for texture in model.list("textures")[:cut["textures"]]:
        sources = []
        walk(texture, lambda item: sources.append(item.get("source")))
        require(all(inside("images", n) for n in sources) and inside("samplers", texture.get("sampler")), CHANGED)
    for accessor in model.list("accessors")[:cut["accessors"]]:
        require(inside("bufferViews", accessor.get("bufferView")), CHANGED)
    for image in model.list("images")[:cut["images"]]:
        require(inside("bufferViews", image.get("bufferView")), CHANGED)

    for key in OURS:
        if key in doc:
            doc[key] = doc[key][:cut[key]]
            if not doc[key]:
                del doc[key]
    for scene in model.list("scenes"):
        scene["nodes"] = [n for n in scene.get("nodes", []) if inside("nodes", n)]
    end = 0
    for index in range(len(model.list("bufferViews"))):
        _, start, length = model.view(index)
        end = max(end, start + length)
    model.bin = model.bin[:end]
    if "buffers" in doc:
        doc["buffers"][0]["byteLength"] = len(model.bin)


class Writer:
    """Appends views and accessors to a model's one buffer."""

    def __init__(self, model):
        self.model = model
        self.extra = bytearray(model.bin)

    def view(self, data, target=None):
        self.extra.extend(b"\x00" * (-len(self.extra) % 8))
        view = {"buffer": 0, "byteOffset": len(self.extra), "byteLength": len(data), "extras": {CLOTHES: True}}
        if target:
            view["target"] = target
        self.extra.extend(data)
        views = self.model.doc.setdefault("bufferViews", [])
        views.append(view)
        return len(views) - 1

    def accessor(self, values, kind, ctype=5126, target=None, bounds_too=False):
        letter = COMPONENTS[ctype][0]
        width = WIDTHS[kind]
        flat = [v for value in values for v in value]
        data = struct.pack("<%d%s" % (len(flat), letter), *flat)
        accessor = {"bufferView": self.view(data, target), "componentType": ctype,
                    "count": len(values), "type": kind, "extras": {CLOTHES: True}}
        if bounds_too:
            accessor["min"] = [min(v[n] for v in values) for n in range(width)]
            accessor["max"] = [max(v[n] for v in values) for n in range(width)]
        accessors = self.model.doc.setdefault("accessors", [])
        accessors.append(accessor)
        return len(accessors) - 1

    def finish(self):
        self.model.bin = bytes(self.extra)
        self.model.doc["buffers"] = [{"byteLength": len(self.model.bin)}]


def dress(model, garments, skin):
    """Add each garment as its own mesh on its own node, skinned when skin is set.

    A garment is a dict: name, points, normals, uvs (or None), triangles,
    influences (list of [(joint, weight)] per point, or None), colour
    (r, g, b, a) and picture (bytes, mime) or None.
    """
    doc = model.doc
    writer = Writer(model)
    scenes = doc.setdefault("scenes", [{"nodes": []}])
    scene = scenes[doc.get("scene", 0)] if whole(doc.get("scene", 0), 0, len(scenes) - 1) else scenes[0]
    scene.setdefault("nodes", [])
    for garment in garments:
        count = len(garment["points"])
        attributes = {
            "POSITION": writer.accessor(garment["points"], "VEC3", target=34962, bounds_too=True),
            "NORMAL": writer.accessor(garment["normals"], "VEC3", target=34962),
        }
        if garment.get("uvs"):
            attributes["TEXCOORD_0"] = writer.accessor(garment["uvs"], "VEC2", target=34962)
        if skin is not None:
            joints, weights = [], []
            for pairs in garment["influences"]:
                pairs = (list(pairs) + [(0, 0.0)] * 4)[:4]
                joints.append(tuple(n for n, _ in pairs))
                weights.append(tuple(w for _, w in pairs))
            attributes["JOINTS_0"] = writer.accessor(joints, "VEC4", ctype=5123, target=34962)
            attributes["WEIGHTS_0"] = writer.accessor(weights, "VEC4", target=34962)
        flat = [(i,) for triangle in garment["triangles"] for i in triangle]
        indices = writer.accessor(flat, "SCALAR", ctype=5125 if count > 65535 else 5123, target=34963)
        material = {
            "name": garment["name"],
            "pbrMetallicRoughness": {"baseColorFactor": list(garment["colour"]),
                                     "metallicFactor": 0.0, "roughnessFactor": 0.9},
            "doubleSided": True,
            "extras": {CLOTHES: True},
        }
        if garment["colour"][3] < 0.999:
            material["alphaMode"] = "BLEND"
        if garment.get("picture"):
            data, mime = garment["picture"]
            images = doc.setdefault("images", [])
            images.append({"bufferView": writer.view(data), "mimeType": mime, "extras": {CLOTHES: True}})
            samplers = doc.setdefault("samplers", [])
            samplers.append({"wrapS": 10497, "wrapT": 10497, "extras": {CLOTHES: True}})
            textures = doc.setdefault("textures", [])
            textures.append({"source": len(images) - 1, "sampler": len(samplers) - 1, "extras": {CLOTHES: True}})
            material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
        materials = doc.setdefault("materials", [])
        materials.append(material)
        meshes = doc.setdefault("meshes", [])
        meshes.append({"name": garment["name"], "extras": {CLOTHES: True},
                       "primitives": [{"attributes": attributes, "indices": indices,
                                       "material": len(materials) - 1, "mode": 4}]})
        node = {"name": garment["name"], "mesh": len(meshes) - 1, "extras": {CLOTHES: True}}
        if skin is not None:
            node["skin"] = skin
        nodes = doc.setdefault("nodes", [])
        nodes.append(node)
        scene["nodes"].append(len(nodes) - 1)
    writer.finish()
    asset = doc.setdefault("asset", {"version": "2.0"})
    asset["generator"] = "Cashel Bridge for Marvelous Designer"


def save_bytes(model):
    text = json.dumps(model.doc, separators=(",", ":")).encode("utf-8")
    text += b" " * (-len(text) % 4)
    binary = model.bin + b"\x00" * (-len(model.bin) % 4)
    parts = [struct.pack("<I4s", len(text), b"JSON"), text]
    if binary:
        parts += [struct.pack("<I4s", len(binary), b"BIN\x00"), binary]
    body_bytes = b"".join(parts)
    out = struct.pack("<4sII", b"glTF", 2, 12 + len(body_bytes)) + body_bytes
    if len(out) > MOST_BYTES:
        raise Problem("The dressed character would be larger than 512 MB. Make the clothes simpler, then send again.")
    return out
