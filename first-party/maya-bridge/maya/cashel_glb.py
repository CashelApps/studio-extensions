# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Read and write the GLB models Studio sends, in plain Python.

Maya has no glTF reader or writer of its own, so the bridge carries this
one, written from scratch against the public glTF 2.0 specification. It
turns a GLB into a plain description of its parts (nodes, meshes,
materials, pictures, skins and animations) and writes that description
back as a GLB. Nothing here needs Maya, so it is tested on its own.
"""

import base64
import json
import struct

from cashel_job import Problem, checked, require, short
import cashel_maths as maths

MOST_JSON = 64 * 1024 * 1024
MOST_VALUES = 16 * 1024 * 1024
GENERATOR = "Cashel Bridge for Maya"
DAMAGED = "The GLB is damaged or not one the bridge can read. Export it again from the program that made it."
# The most seconds of animation a model may hold in all.
MOST_SECONDS = 3600
TOO_LONG = "This model has more than an hour of animation, more than the bridge carries. Shorten its clips, then try again."
SECOND_UVS = ("This model's material uses a second set of texture positions (UVs), as baked shading does. The bridge "
              "can't carry them through Maya yet, so nothing was changed. Edit it in a program that keeps them, such "
              "as Blender.")
MORPHS = ("This model has blend shapes (morph targets). The bridge can't carry them through Maya yet, "
          "so nothing was changed. Edit it in a program that keeps them, such as Blender.")
COMPONENTS = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
NORMALISED = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}
PATHS = {"translation": 3, "rotation": 4, "scale": 3}
SLOTS = ("base", "metal_rough", "normal", "occlusion", "emissive")
PNG = b"\x89PNG\r\n\x1a\n"
JPEG = b"\xff\xd8\xff"


def picture_kind(data):
    if data.startswith(PNG):
        return "image/png"
    if data.startswith(JPEG):
        return "image/jpeg"
    raise Problem("Use PNG or JPEG pictures for the model's textures.")


def damaged(condition):
    require(condition, DAMAGED)


def integer(value, least=0, most=None):
    return (type(value) is int and value >= least and (most is None or value <= most))


def numbers(value, size):
    return (isinstance(value, list) and len(value) == size and maths.finite(value))


def chunks(path):
    """The JSON document and the binary chunk of a GLB file."""
    with open(checked(path), "rb") as file:
        data = file.read()
    damaged(len(data) >= 20)
    magic, version, size = struct.unpack_from("<4sII", data, 0)
    damaged(magic == b"glTF" and version == 2 and size == len(data))
    length, kind = struct.unpack_from("<I4s", data, 12)
    damaged(kind == b"JSON" and 0 < length <= min(size - 20, MOST_JSON))
    try:
        document = json.loads(data[20:20 + length].decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise Problem(DAMAGED) from None
    damaged(isinstance(document, dict))
    binary = None
    at = 20 + length
    at += (-at) % 4
    if at + 8 <= size:
        length, kind = struct.unpack_from("<I4s", data, at)
        damaged(kind == b"BIN\x00" and at + 8 + length <= size)
        binary = data[at + 8:at + 8 + length]
    return document, binary


class Reader:
    def __init__(self, document, binary):
        self.doc = document
        self.buffers = []
        for n, buffer in enumerate(self.list("buffers")):
            damaged(isinstance(buffer, dict) and integer(buffer.get("byteLength")))
            uri = buffer.get("uri")
            if uri is None:
                damaged(n == 0 and binary is not None)
                data = binary
            else:
                data = self.data_uri(uri)
            damaged(len(data) >= buffer["byteLength"])
            self.buffers.append(data)

    def list(self, key):
        value = self.doc.get(key, [])
        damaged(isinstance(value, list))
        return value

    def item(self, key, index):
        items = self.list(key)
        damaged(integer(index, 0, len(items) - 1) and isinstance(items[index], dict))
        return items[index]

    @staticmethod
    def data_uri(uri):
        damaged(isinstance(uri, str) and uri.startswith("data:") and ";base64," in uri)
        try:
            return base64.b64decode(uri.split(";base64,", 1)[1], validate=True)
        except ValueError:
            raise Problem(DAMAGED) from None

    def view(self, index):
        view = self.item("bufferViews", index)
        buffer = view.get("buffer")
        damaged(integer(buffer, 0, len(self.buffers) - 1))
        offset, length = view.get("byteOffset", 0), view.get("byteLength")
        damaged(integer(offset) and integer(length) and offset + length <= len(self.buffers[buffer]))
        stride = view.get("byteStride")
        damaged(stride is None or integer(stride, 4, 252))
        return self.buffers[buffer][offset:offset + length], stride

    def accessor(self, index, kinds, normalise=False):
        accessor = self.item("accessors", index)
        require("sparse" not in accessor,
                "This GLB keeps some values in a packed form (sparse accessors) that the bridge can't read. "
                "Export it again without that option.")
        kind, ctype, count = accessor.get("type"), accessor.get("componentType"), accessor.get("count")
        damaged(kind in kinds and ctype in COMPONENTS and integer(count, 1, MOST_VALUES))
        width = WIDTHS[kind]
        code, size = COMPONENTS[ctype]
        element = width * size
        if "bufferView" not in accessor:
            return [tuple([0.0] * width) if width > 1 else 0.0] * count
        data, stride = self.view(accessor["bufferView"])
        stride = stride or element
        offset = accessor.get("byteOffset", 0)
        damaged(integer(offset) and offset % size == 0 and stride >= element)
        damaged(offset + stride * (count - 1) + element <= len(data))
        shape = struct.Struct("<" + code * width)
        values = [shape.unpack_from(data, offset + n * stride) for n in range(count)]
        if ctype == 5126:
            damaged(all(maths.finite(v) for v in values))
        elif normalise or accessor.get("normalized"):
            scale = NORMALISED.get(ctype)
            damaged(scale is not None)
            values = [tuple(max(-1.0, c / scale) for c in v) for v in values]
        return [v[0] for v in values] if width == 1 else values


def read(path):
    """The plain description of the GLB at path."""
    document, binary = chunks(path)
    asset = document.get("asset")
    damaged(isinstance(asset, dict) and isinstance(asset.get("version"), str) and asset["version"].startswith("2."))
    required = document.get("extensionsRequired", [])
    damaged(isinstance(required, list))
    if required:
        names = ", ".join(short(str(name)) for name in required[:4])
        raise Problem(f"This GLB needs {names}, which the bridge can't read. Export it again from the program "
                      "that made it without compression or other extensions.")
    reader = Reader(document, binary)
    scene = {"nodes": [], "meshes": [], "materials": [], "images": [], "skins": [], "animations": []}
    # Parts of the look glTF adds with extensions, which Maya's copy loses.
    used = document.get("extensionsUsed", [])
    damaged(isinstance(used, list))
    scene["lost"] = sorted({short(name) for name in used if isinstance(name, str)})[:8]

    nodes = reader.list("nodes")
    parents = [None] * len(nodes)
    for n, node in enumerate(nodes):
        damaged(isinstance(node, dict))
        children = node.get("children", [])
        damaged(isinstance(children, list))
        for child in children:
            damaged(integer(child, 0, len(nodes) - 1) and parents[child] is None and child != n)
            parents[child] = n
    scenes = reader.list("scenes")
    if scenes:
        chosen = document.get("scene", 0)
        roots = reader.item("scenes", chosen).get("nodes", [])
        damaged(isinstance(roots, list) and all(integer(r, 0, len(nodes) - 1) and parents[r] is None for r in roots))
    else:
        roots = [n for n in range(len(nodes)) if parents[n] is None]
    # Walk from the scene's roots, parents first. A node seen twice means a loop.
    order, seen, stack = [], set(), list(reversed(roots))
    while stack:
        n = stack.pop()
        damaged(n not in seen)
        seen.add(n)
        order.append(n)
        stack.extend(reversed(nodes[n].get("children", [])))
    damaged(len(order) <= 65536)
    place = {n: i for i, n in enumerate(order)}

    used_meshes, used_skins = {}, {}
    for n in order:
        node = nodes[n]
        name = node.get("name")
        entry = {"name": name if isinstance(name, str) else "", "parent": place.get(parents[n]),
                 "mesh": None, "skin": None}
        if "matrix" in node:
            damaged(numbers(node["matrix"], 16))
            entry["t"], entry["r"], entry["s"] = maths.decompose(node["matrix"])
        else:
            t, r, s = node.get("translation", [0, 0, 0]), node.get("rotation", [0, 0, 0, 1]), node.get("scale", [1, 1, 1])
            damaged(numbers(t, 3) and numbers(r, 4) and numbers(s, 3))
            entry["t"], entry["r"], entry["s"] = tuple(map(float, t)), maths.normalised(r), tuple(map(float, s))
        if "extras" in node:
            entry["extras"] = node["extras"]
        if "mesh" in node:
            reader.item("meshes", node["mesh"])
            entry["mesh"] = used_meshes.setdefault(node["mesh"], len(used_meshes))
        if "skin" in node:
            damaged("mesh" in node)
            reader.item("skins", node["skin"])
            entry["skin"] = used_skins.setdefault(node["skin"], len(used_skins))
        require("weights" not in node, MORPHS)
        scene["nodes"].append(entry)

    used_materials, used_images = {}, {}

    def texture(info):
        damaged(isinstance(info, dict) and integer(info.get("texCoord", 0)))
        require(info.get("texCoord", 0) == 0, SECOND_UVS)
        source = reader.item("textures", info.get("index"))
        image = source.get("source")
        reader.item("images", image)
        out = {"image": used_images.setdefault(image, len(used_images))}
        if "sampler" in source:
            sampler = reader.item("samplers", source["sampler"])
            kept = {k: sampler[k] for k in ("magFilter", "minFilter", "wrapS", "wrapT")
                    if integer(sampler.get(k))}
            if kept:
                out["sampler"] = kept
        return out

    for index in sorted(used_meshes, key=used_meshes.get):
        mesh = reader.item("meshes", index)
        prims = mesh.get("primitives")
        damaged(isinstance(prims, list) and prims)
        out = {"name": mesh.get("name") if isinstance(mesh.get("name"), str) else "", "primitives": []}
        for prim in prims:
            damaged(isinstance(prim, dict) and isinstance(prim.get("attributes"), dict))
            require(prim.get("mode", 4) == 4,
                    "This model has points or lines. The bridge carries only meshes made of triangles.")
            require(not prim.get("targets"), MORPHS)
            attrs = prim["attributes"]
            damaged("POSITION" in attrs)
            p = {"positions": reader.accessor(attrs["POSITION"], ("VEC3",))}
            count = len(p["positions"])
            for key, name, kinds in (("normals", "NORMAL", ("VEC3",)), ("uvs", "TEXCOORD_0", ("VEC2",)),
                                     ("colors", "COLOR_0", ("VEC3", "VEC4"))):
                if name in attrs:
                    values = reader.accessor(attrs[name], kinds, normalise=key == "colors")
                    damaged(len(values) == count)
                    if key == "colors" and len(values[0]) == 3:
                        values = [v + (1.0,) for v in values]
                    p[key] = values
            if "JOINTS_0" in attrs:
                damaged("WEIGHTS_0" in attrs)
                joints, weights = [], []
                for set_number in range(4):
                    jk, wk = f"JOINTS_{set_number}", f"WEIGHTS_{set_number}"
                    if jk not in attrs:
                        break
                    damaged(wk in attrs)
                    js = reader.accessor(attrs[jk], ("VEC4",))
                    ws = reader.accessor(attrs[wk], ("VEC4",), normalise=True)
                    damaged(len(js) == count and len(ws) == count)
                    damaged(all(isinstance(c, int) for j in js for c in j))
                    joints.append(js)
                    weights.append(ws)
                p["joints"], p["weights"] = strongest(joints, weights, count)
            if "indices" in prim:
                indices = reader.accessor(prim["indices"], ("SCALAR",))
                damaged(all(isinstance(i, int) for i in indices))
            else:
                indices = list(range(count))
            damaged(len(indices) % 3 == 0 and all(0 <= i < count for i in indices))
            p["indices"] = list(indices)
            if "material" in prim:
                reader.item("materials", prim["material"])
                p["material"] = used_materials.setdefault(prim["material"], len(used_materials))
            out["primitives"].append(p)
        scene["meshes"].append(out)

    for index in sorted(used_materials, key=used_materials.get):
        material = reader.item("materials", index)
        pbr = material.get("pbrMetallicRoughness", {})
        damaged(isinstance(pbr, dict))
        out = {"name": material.get("name") if isinstance(material.get("name"), str) else "",
               "color": tuple(pbr.get("baseColorFactor", [1, 1, 1, 1])),
               "metal": pbr.get("metallicFactor", 1.0), "rough": pbr.get("roughnessFactor", 1.0),
               "emissive": tuple(material.get("emissiveFactor", [0, 0, 0])),
               "alpha_mode": material.get("alphaMode", "OPAQUE"), "alpha_cutoff": material.get("alphaCutoff", 0.5),
               "double_sided": material.get("doubleSided", False), "maps": {}}
        damaged(numbers(list(out["color"]), 4) and numbers(list(out["emissive"]), 3)
                and maths.finite([out["metal"], out["rough"], out["alpha_cutoff"]])
                and out["alpha_mode"] in ("OPAQUE", "MASK", "BLEND") and isinstance(out["double_sided"], bool))
        for slot, info in (("base", pbr.get("baseColorTexture")), ("metal_rough", pbr.get("metallicRoughnessTexture")),
                           ("normal", material.get("normalTexture")), ("occlusion", material.get("occlusionTexture")),
                           ("emissive", material.get("emissiveTexture"))):
            if info is not None:
                out["maps"][slot] = texture(info)
        normal, occlusion = material.get("normalTexture") or {}, material.get("occlusionTexture") or {}
        out["normal_scale"] = normal.get("scale", 1.0)
        out["occlusion_strength"] = occlusion.get("strength", 1.0)
        damaged(maths.finite([out["normal_scale"], out["occlusion_strength"]]))
        if "extras" in material:
            out["extras"] = material["extras"]
        scene["materials"].append(out)

    for index in sorted(used_images, key=used_images.get):
        image = reader.item("images", index)
        if "bufferView" in image:
            data, _ = reader.view(image["bufferView"])
        else:
            data = reader.data_uri(image.get("uri"))
        name = image.get("name")
        scene["images"].append({"name": name if isinstance(name, str) else "", "mime": picture_kind(data),
                                "data": bytes(data)})

    node_of = place
    for index in sorted(used_skins, key=used_skins.get):
        skin = reader.item("skins", index)
        joints = skin.get("joints")
        damaged(isinstance(joints, list) and joints and all(j in node_of for j in joints)
                and len(set(joints)) == len(joints))
        if "inverseBindMatrices" in skin:
            ibms = reader.accessor(skin["inverseBindMatrices"], ("MAT4",))
            damaged(len(ibms) >= len(joints))
            ibms = [list(m) for m in ibms[:len(joints)]]
        else:
            ibms = [list(maths.IDENTITY) for _ in joints]
        name = skin.get("name")
        scene["skins"].append({"name": name if isinstance(name, str) else "",
                               "joints": [node_of[j] for j in joints], "ibms": ibms})
    for node in scene["nodes"]:
        if node["skin"] is not None:
            limit = len(scene["skins"][node["skin"]]["joints"])
            for prim in scene["meshes"][node["mesh"]]["primitives"]:
                damaged("joints" in prim and all(j < limit for js in prim["joints"] for j in js))

    seconds = 0.0
    for animation in reader.list("animations"):
        damaged(isinstance(animation, dict))
        samplers = animation.get("samplers")
        channels = animation.get("channels")
        damaged(isinstance(samplers, list) and isinstance(channels, list))
        out = {"name": animation.get("name") if isinstance(animation.get("name"), str) else "", "channels": []}
        for channel in channels:
            damaged(isinstance(channel, dict) and isinstance(channel.get("target"), dict))
            target = channel["target"]
            path = target.get("path")
            require(path != "weights", MORPHS)
            damaged(path in PATHS)
            if target.get("node") not in node_of:
                continue
            sampler_index = channel.get("sampler")
            damaged(integer(sampler_index, 0, len(samplers) - 1) and isinstance(samplers[sampler_index], dict))
            sampler = samplers[sampler_index]
            interpolation = sampler.get("interpolation", "LINEAR")
            damaged(interpolation in ("LINEAR", "STEP", "CUBICSPLINE"))
            times = reader.accessor(sampler.get("input"), ("SCALAR",))
            damaged(all(isinstance(t, float) for t in times)
                    and all(a <= b for a, b in zip(times, times[1:])) and times[0] >= 0)
            kind = "VEC4" if path == "rotation" else "VEC3"
            values = reader.accessor(sampler.get("output"), (kind,))
            if interpolation == "CUBICSPLINE":
                damaged(len(values) == 3 * len(times))
                values = values[1::3]
            damaged(len(values) == len(times))
            if path == "rotation":
                values = [maths.normalised(v) for v in values]
            out["channels"].append({"node": node_of[target["node"]], "path": path, "times": list(times),
                                    "values": [tuple(v) for v in values],
                                    "step": interpolation == "STEP"})
        if out["channels"]:
            seconds += max(channel["times"][-1] for channel in out["channels"])
            require(seconds <= MOST_SECONDS, TOO_LONG)
            if "extras" in animation:
                out["extras"] = animation["extras"]
            scene["animations"].append(out)
    return scene


def strongest(joints, weights, count):
    """The four strongest joints of each vertex, their weights adding to one."""
    out_j, out_w = [], []
    for v in range(count):
        pairs = {}
        for js, ws in zip(joints, weights):
            for j, w in zip(js[v], ws[v]):
                if w > 0:
                    pairs[j] = pairs.get(j, 0.0) + w
        best = sorted(pairs.items(), key=lambda p: (-p[1], p[0]))[:4]
        total = sum(w for _, w in best)
        if total <= 0:
            best, total = [(0, 1.0)], 1.0
        best += [(0, 0.0)] * (4 - len(best))
        out_j.append(tuple(j for j, _ in best))
        out_w.append(tuple(w / total for _, w in best))
    return out_j, out_w


class Writer:
    def __init__(self):
        self.blob = bytearray()
        self.doc = {"asset": {"version": "2.0", "generator": GENERATOR}, "bufferViews": [], "accessors": []}

    def view(self, data, target=None):
        self.blob.extend(b"\x00" * ((-len(self.blob)) % 4))
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.blob.extend(data)
        self.doc["bufferViews"].append(view)
        return len(self.doc["bufferViews"]) - 1

    def accessor(self, values, kind, ctype=5126, target=None, bounds=False, normalized=False):
        width = WIDTHS[kind]
        code, _ = COMPONENTS[ctype]
        values = [tuple(v) if isinstance(v, (tuple, list)) else (v,) for v in values]
        flat = [c for v in values for c in v]
        data = struct.pack("<" + code * len(flat), *flat)
        accessor = {"bufferView": self.view(data, target), "componentType": ctype,
                    "count": len(values), "type": kind}
        if normalized:
            accessor["normalized"] = True
        if bounds:
            accessor["min"] = [min(v[i] for v in values) for i in range(width)]
            accessor["max"] = [max(v[i] for v in values) for i in range(width)]
        self.doc["accessors"].append(accessor)
        return len(self.doc["accessors"]) - 1

    def finish(self):
        self.doc["buffers"] = [{"byteLength": len(self.blob)}]
        text = json.dumps(self.doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        text += b" " * ((-len(text)) % 4)
        blob = bytes(self.blob) + b"\x00" * ((-len(self.blob)) % 4)
        size = 12 + 8 + len(text) + 8 + len(blob)
        return (struct.pack("<4sII", b"glTF", 2, size) + struct.pack("<I4s", len(text), b"JSON") + text
                + struct.pack("<I4s", len(blob), b"BIN\x00") + blob)


def write(scene):
    """GLB bytes for a plain description, in the shape read() gives."""
    out = Writer()
    doc = out.doc
    nodes = scene["nodes"]
    doc["nodes"] = []
    for node in nodes:
        entry = {}
        if node.get("name"):
            entry["name"] = node["name"]
        t, r, s = node["t"], maths.normalised(node["r"]), node["s"]
        if any(abs(c) > 0 for c in t):
            entry["translation"] = [float(c) for c in t]
        if tuple(r) != (0.0, 0.0, 0.0, 1.0):
            entry["rotation"] = [float(c) for c in r]
        if tuple(s) != (1.0, 1.0, 1.0):
            entry["scale"] = [float(c) for c in s]
        if node.get("mesh") is not None:
            entry["mesh"] = node["mesh"]
        if node.get("skin") is not None:
            entry["skin"] = node["skin"]
        if "extras" in node:
            entry["extras"] = node["extras"]
        doc["nodes"].append(entry)
    for n, node in enumerate(nodes):
        if node.get("parent") is not None:
            doc["nodes"][node["parent"]].setdefault("children", []).append(n)
    doc["scene"] = 0
    doc["scenes"] = [{"nodes": [n for n, node in enumerate(nodes) if node.get("parent") is None]}]

    images = []
    for image in scene["images"]:
        entry = {"bufferView": out.view(image["data"]), "mimeType": picture_kind(image["data"])}
        if image.get("name"):
            entry["name"] = image["name"]
        images.append(entry)
    textures, samplers = [], []

    def texture(info):
        entry = {"source": info["image"]}
        if info.get("sampler"):
            if info["sampler"] not in samplers:
                samplers.append(info["sampler"])
            entry["sampler"] = samplers.index(info["sampler"])
        if entry not in textures:
            textures.append(entry)
        return {"index": textures.index(entry)}

    materials = []
    for material in scene["materials"]:
        pbr = {}
        if tuple(material["color"]) != (1.0, 1.0, 1.0, 1.0):
            pbr["baseColorFactor"] = [float(c) for c in material["color"]]
        if material["metal"] != 1.0:
            pbr["metallicFactor"] = float(material["metal"])
        if material["rough"] != 1.0:
            pbr["roughnessFactor"] = float(material["rough"])
        maps = material.get("maps", {})
        if "base" in maps:
            pbr["baseColorTexture"] = texture(maps["base"])
        if "metal_rough" in maps:
            pbr["metallicRoughnessTexture"] = texture(maps["metal_rough"])
        entry = {"pbrMetallicRoughness": pbr}
        if material.get("name"):
            entry["name"] = material["name"]
        if "normal" in maps:
            entry["normalTexture"] = texture(maps["normal"])
            if material.get("normal_scale", 1.0) != 1.0:
                entry["normalTexture"]["scale"] = float(material["normal_scale"])
        if "occlusion" in maps:
            entry["occlusionTexture"] = texture(maps["occlusion"])
            if material.get("occlusion_strength", 1.0) != 1.0:
                entry["occlusionTexture"]["strength"] = float(material["occlusion_strength"])
        if "emissive" in maps:
            entry["emissiveTexture"] = texture(maps["emissive"])
        if any(material.get("emissive", (0, 0, 0))):
            entry["emissiveFactor"] = [float(c) for c in material["emissive"]]
        if material.get("alpha_mode", "OPAQUE") != "OPAQUE":
            entry["alphaMode"] = material["alpha_mode"]
            if material["alpha_mode"] == "MASK" and material.get("alpha_cutoff", 0.5) != 0.5:
                entry["alphaCutoff"] = float(material["alpha_cutoff"])
        if material.get("double_sided"):
            entry["doubleSided"] = True
        if "extras" in material:
            entry["extras"] = material["extras"]
        materials.append(entry)

    meshes = []
    for mesh in scene["meshes"]:
        prims = []
        for prim in mesh["primitives"]:
            count = len(prim["positions"])
            attrs = {"POSITION": out.accessor(prim["positions"], "VEC3", target=34962, bounds=True)}
            if prim.get("normals"):
                attrs["NORMAL"] = out.accessor(prim["normals"], "VEC3", target=34962)
            if prim.get("uvs"):
                attrs["TEXCOORD_0"] = out.accessor(prim["uvs"], "VEC2", target=34962)
            if prim.get("colors"):
                attrs["COLOR_0"] = out.accessor(prim["colors"], "VEC4", target=34962)
            if prim.get("joints"):
                attrs["JOINTS_0"] = out.accessor(prim["joints"], "VEC4", ctype=5123, target=34962)
                attrs["WEIGHTS_0"] = out.accessor(prim["weights"], "VEC4", target=34962)
            entry = {"attributes": attrs,
                     "indices": out.accessor(prim["indices"], "SCALAR", ctype=5123 if count < 65536 else 5125,
                                             target=34963)}
            if prim.get("material") is not None:
                entry["material"] = prim["material"]
            prims.append(entry)
        entry = {"primitives": prims}
        if mesh.get("name"):
            entry["name"] = mesh["name"]
        meshes.append(entry)

    skins = []
    for skin in scene["skins"]:
        entry = {"joints": list(skin["joints"]),
                 "inverseBindMatrices": out.accessor([tuple(m) for m in skin["ibms"]], "MAT4")}
        if skin.get("name"):
            entry["name"] = skin["name"]
        skins.append(entry)

    animations = []
    for animation in scene["animations"]:
        samplers_out, channels = [], []
        for channel in animation["channels"]:
            kind = "VEC4" if channel["path"] == "rotation" else "VEC3"
            sampler = {"input": out.accessor(channel["times"], "SCALAR", bounds=True),
                       "output": out.accessor(channel["values"], kind)}
            if channel.get("step"):
                sampler["interpolation"] = "STEP"
            samplers_out.append(sampler)
            channels.append({"sampler": len(samplers_out) - 1,
                             "target": {"node": channel["node"], "path": channel["path"]}})
        entry = {"samplers": samplers_out, "channels": channels}
        if animation.get("name"):
            entry["name"] = animation["name"]
        if "extras" in animation:
            entry["extras"] = animation["extras"]
        animations.append(entry)

    for key, value in (("meshes", meshes), ("materials", materials), ("textures", textures),
                       ("samplers", samplers), ("images", images), ("skins", skins), ("animations", animations)):
        if value:
            doc[key] = value
    for key in ("bufferViews", "accessors"):
        if not doc[key]:
            del doc[key]
    return out.finish()


def save(scene, path):
    """Write a GLB to path, then read it back, so only a whole file is kept."""
    data = write(scene)
    with open(path, "wb") as file:
        file.write(data)
    read(path)
    return len(data)


def triangles(scene):
    return sum(len(p["indices"]) // 3 for m in scene["meshes"] for p in m["primitives"])


def vertices(scene):
    return sum(len(p["positions"]) for m in scene["meshes"] for p in m["primitives"])

