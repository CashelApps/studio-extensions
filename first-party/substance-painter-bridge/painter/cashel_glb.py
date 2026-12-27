# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See the NOTICE-cashel file of the plugin it ships in.
"""Put new texture maps on a GLB's materials and keep everything else.

Pure Python with nothing else imported, so it runs in any app's Python.
Written from scratch against the glTF 2.0 specification; it copies no code
from any app or connector. The same file ships in each Substance bridge.
"""

import hashlib
import json
import struct

MAGIC = b"glTF"
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942
MOST_JSON = 64 * 1024 * 1024
PNG = b"\x89PNG\r\n\x1a\n"
# The maps a material takes back: its colour; one picture packing roughness
# (green) and metalness (blue) as glTF reads them, with ambient occlusion
# in its red (`orm`) or nothing there (`mr`); its normal map in OpenGL's
# direction; and its glow.
SLOTS = ("base", "orm", "mr", "normal", "emissive")
# Smooth, repeating sampling, the glTF default for painted maps.
SAMPLER = {"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}
SPECULAR_GLOSSINESS = "KHR_materials_pbrSpecularGlossiness"


class GlbProblem(ValueError):
    """A plain, path-free reason the model can't take the maps."""


def need(condition, message):
    if not condition:
        raise GlbProblem(message)


def read(data):
    """A GLB's JSON document and its binary chunk (empty when it has none)."""
    message = "The model is not a whole GLB file."
    need(len(data) >= 20, message)
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    need(magic == MAGIC and version == 2 and length == len(data), message)
    size, kind = struct.unpack_from("<II", data, 12)
    need(kind == JSON_CHUNK and 0 < size <= min(MOST_JSON, length - 20), message)
    document = json.loads(bytes(data[20:20 + size]).decode("utf-8"))
    need(isinstance(document, dict), message)
    binary = b""
    at = 20 + size
    if at + 8 <= length:
        size, kind = struct.unpack_from("<II", data, at)
        need(kind == BIN_CHUNK and at + 8 + size <= length, message)
        binary = bytes(data[at + 8:at + 8 + size])
    return document, binary


def write(document, binary):
    """A GLB of `document` and `binary`, each padded to four bytes."""
    text = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    text += b" " * (-len(text) % 4)
    chunks = struct.pack("<II", len(text), JSON_CHUNK) + text
    if binary:
        padded = binary + b"\0" * (-len(binary) % 4)
        chunks += struct.pack("<II", len(padded), BIN_CHUNK) + padded
    return struct.pack("<4sII", MAGIC, 2, 12 + len(chunks)) + chunks


def listed(document, key):
    value = document.get(key, [])
    need(isinstance(value, list) and all(isinstance(item, dict) for item in value),
         "The model's GLB is damaged.")
    return value


def materials(document):
    """Each material's name, numbered in order. A model with none gets one."""
    found = listed(document, "materials")
    if not found:
        return ["Material"]
    return [item["name"] if isinstance(item.get("name"), str) and item["name"].strip()
            else f"material{index}" for index, item in enumerate(found)]


def primitives(document):
    for mesh in listed(document, "meshes"):
        parts = mesh.get("primitives", [])
        need(isinstance(parts, list), "The model's GLB is damaged.")
        for part in parts:
            need(isinstance(part, dict) and isinstance(part.get("attributes", {}), dict),
                 "The model's GLB is damaged.")
            yield part


def walk(node, visit, skip=()):
    """Call `visit(owner, key, value)` for every member of every object."""
    stack = [(None, None, node)]
    while stack:
        owner, key, value = stack.pop()
        if owner is not None:
            visit(owner, key, value)
        if isinstance(value, dict):
            for name, item in value.items():
                if owner is None and name in skip:
                    continue
                stack.append((value, name, item))
        elif isinstance(value, list):
            for index, item in enumerate(value):
                stack.append((value, index, item))


def texture_refs(document):
    """Every texture info object: a member named like `...Texture` with an index."""
    found = []

    def visit(_owner, key, value):
        if (isinstance(key, str) and key.endswith("Texture") and isinstance(value, dict)
                and type(value.get("index")) is int):
            found.append(value)
    walk(document, visit, skip=("textures", "images", "samplers", "bufferViews",
                                "buffers", "accessors"))
    return found


def view_refs(document):
    """Every object naming a buffer view, outside the buffer views themselves."""
    found = []

    def visit(owner, key, value):
        if key == "bufferView" and type(value) is int and isinstance(owner, dict):
            found.append(owner)
    walk(document, visit, skip=("bufferViews", "buffers"))
    return found


def image_sources(texture):
    """A texture's picture and those its extensions name, such as a WebP one."""
    sources = []
    if type(texture.get("source")) is int:
        sources.append((texture, "source"))
    extensions = texture.get("extensions")
    if isinstance(extensions, dict):
        for value in extensions.values():
            if isinstance(value, dict) and type(value.get("source")) is int:
                sources.append((value, "source"))
    return sources


def can_pack(document):
    """Whether the binary chunk is the model's one buffer and may be rewritten."""
    buffers = listed(document, "buffers")
    used = document.get("extensionsUsed", [])
    return (len(buffers) <= 1 and all("uri" not in buffer for buffer in buffers)
            and isinstance(used, list) and "EXT_meshopt_compression" not in used
            and "extensions" not in document)


def drop_unused(document, binary, candidates):
    """Remove the textures, pictures and their bytes that nothing uses any more.

    Only those the rewritten materials used before are taken away, and only
    when no other part of the model still names them.
    """
    textures = listed(document, "textures")
    images = listed(document, "images")
    views = listed(document, "bufferViews")
    used = {ref["index"] for ref in texture_refs(document)}
    gone_textures = {i for i in candidates if 0 <= i < len(textures) and i not in used}
    if not gone_textures:
        return binary
    kept_images = {texture[key] for i, texture in enumerate(textures) if i not in gone_textures
                   for texture, key in image_sources(texture)}
    gone_images = {owner[key] for i in gone_textures for owner, key in image_sources(textures[i])
                   if 0 <= owner[key] < len(images) and owner[key] not in kept_images}
    renumber_textures = renumbered(len(textures), gone_textures)
    for ref in texture_refs(document):
        ref["index"] = renumber_textures[ref["index"]]
    document["textures"] = [t for i, t in enumerate(textures) if i not in gone_textures]
    renumber_images = renumbered(len(images), gone_images)
    for texture in document["textures"]:
        for owner, key in image_sources(texture):
            owner[key] = renumber_images[owner[key]]
    candidate_views = {images[i].get("bufferView") for i in gone_images}
    document["images"] = [image for i, image in enumerate(images) if i not in gone_images]
    if not document["textures"]:
        del document["textures"]
    if not document["images"]:
        del document["images"]
    named = {owner["bufferView"] for owner in view_refs(document)}
    gone_views = {i for i in candidate_views
                  if type(i) is int and 0 <= i < len(views) and i not in named}
    if not gone_views:
        return binary
    kept_bytes = 0
    for i, view in enumerate(views):
        start, size = view.get("byteOffset", 0), view.get("byteLength")
        need(type(start) is int and type(size) is int and 0 <= start and 0 <= size
             and start + size <= len(binary), "The model's GLB is damaged.")
        kept_bytes += size if i not in gone_views else 0
    if kept_bytes > len(binary):
        # Views that share bytes would each get a copy. The old pictures'
        # bytes stay in the file instead, so it can only shrink here.
        return binary
    renumber_views = renumbered(len(views), gone_views)
    for owner in view_refs(document):
        owner["bufferView"] = renumber_views[owner["bufferView"]]
    packed = bytearray()
    kept = []
    for i, view in enumerate(views):
        if i in gone_views:
            continue
        start = view.get("byteOffset", 0)
        size = view["byteLength"]
        # Keep each view's place within four bytes, which its accessors rely on.
        packed += b"\0" * ((start - len(packed)) % 4)
        view["byteOffset"] = len(packed)
        packed += binary[start:start + size]
        kept.append(view)
    document["bufferViews"] = kept
    return bytes(packed)


def renumbered(count, gone):
    numbers, next_number = {}, 0
    for i in range(count):
        if i not in gone:
            numbers[i] = next_number
            next_number += 1
    return numbers


def add_png(document, binary, png, made):
    """The texture showing `png`, added once however many materials use it."""
    need(isinstance(png, (bytes, bytearray)) and bytes(png[:8]) == PNG,
         "A map came back that is not a PNG.")
    png = bytes(png)
    if png in made:
        return made[png], binary
    samplers = document.setdefault("samplers", [])
    sampler = next((i for i, item in enumerate(samplers) if item == SAMPLER), None)
    if sampler is None:
        samplers.append(dict(SAMPLER))
        sampler = len(samplers) - 1
    binary = binary + b"\0" * (-len(binary) % 4)
    views = document.setdefault("bufferViews", [])
    views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(png)})
    binary += png
    images = document.setdefault("images", [])
    images.append({"bufferView": len(views) - 1, "mimeType": "image/png"})
    textures = document.setdefault("textures", [])
    textures.append({"sampler": sampler, "source": len(images) - 1})
    made[png] = len(textures) - 1
    return made[png], binary


def retexture(data, maps):
    """`data` with each numbered material in `maps` showing its new maps.

    `maps` is {material number: {slot: PNG bytes}} for the slots in SLOTS.
    A material's maps replace all its own: a slot not given is taken away,
    so what comes back is the whole material the app made.
    """
    document, binary = read(data)
    need(isinstance(maps, dict) and maps, "No maps came back.")
    found = listed(document, "materials")
    if not found:
        document["materials"] = found = [{"name": "Material"}]
        for part in primitives(document):
            part.setdefault("material", 0)
    for number, slots in maps.items():
        need(type(number) is int and 0 <= number < len(found) and isinstance(slots, dict)
             and set(slots) <= set(SLOTS) and not {"orm", "mr"} <= set(slots),
             "The maps name a material the model doesn't have.")
    for part in primitives(document):
        if part.get("material") in maps:
            need("TEXCOORD_0" in part["attributes"],
                 "Part of the model has no UV map, so it can't show textures. "
                 "Unwrap it first, for example in Blender, then try again.")
    buffers = listed(document, "buffers")
    need(not buffers or "uri" not in buffers[0],
         "Save the model as a GLB with its data inside it, then try again.")
    candidates = set()
    for number in maps:
        candidates.update(ref["index"] for ref in texture_refs(found[number]))
        clear(found[number])
    if can_pack(document):
        binary = drop_unused(document, binary, candidates)
    binary = set_maps(document, binary, maps, found)
    return finish(document, binary)


def clear(material):
    pbr = material.get("pbrMetallicRoughness")
    if isinstance(pbr, dict):
        pbr.pop("baseColorTexture", None)
        pbr.pop("metallicRoughnessTexture", None)
    for key in ("normalTexture", "occlusionTexture", "emissiveTexture"):
        material.pop(key, None)
    # Spec-gloss maps go too, before unused pictures are dropped.
    extensions = material.get("extensions")
    if isinstance(extensions, dict):
        extensions.pop(SPECULAR_GLOSSINESS, None)
        if not extensions:
            del material["extensions"]


def set_maps(document, binary, maps, found):
    """Put each material's maps on it. Returns the binary chunk with the PNGs."""
    made = {}
    for number in sorted(maps):
        material, slots = found[number], maps[number]
        clear(material)
        pbr = material.get("pbrMetallicRoughness")
        if not isinstance(pbr, dict):
            pbr = material["pbrMetallicRoughness"] = {}
        if "base" in slots:
            index, binary = add_png(document, binary, slots["base"], made)
            pbr["baseColorTexture"] = {"index": index}
            pbr["baseColorFactor"] = [1.0, 1.0, 1.0, 1.0]
        packed = "orm" if "orm" in slots else "mr" if "mr" in slots else None
        if packed:
            index, binary = add_png(document, binary, slots[packed], made)
            pbr["metallicRoughnessTexture"] = {"index": index}
            pbr["metallicFactor"] = 1.0
            pbr["roughnessFactor"] = 1.0
            if packed == "orm":
                material["occlusionTexture"] = {"index": index}
        if "normal" in slots:
            index, binary = add_png(document, binary, slots["normal"], made)
            material["normalTexture"] = {"index": index}
        if "emissive" in slots:
            index, binary = add_png(document, binary, slots["emissive"], made)
            material["emissiveTexture"] = {"index": index}
            material["emissiveFactor"] = [1.0, 1.0, 1.0]
        else:
            material.pop("emissiveFactor", None)
    still = any(isinstance(m.get("extensions"), dict) and SPECULAR_GLOSSINESS in m["extensions"]
                for m in found)
    for key in ("extensionsUsed", "extensionsRequired"):
        names = document.get(key)
        if isinstance(names, list) and not still and SPECULAR_GLOSSINESS in names:
            names.remove(SPECULAR_GLOSSINESS)
            if not names:
                del document[key]
    return binary


def finish(document, binary):
    buffers = document.setdefault("buffers", [])
    if not buffers:
        buffers.append({})
    buffers[0]["byteLength"] = len(binary)
    return write(document, binary)


def shape(data):
    """A fingerprint of the model's shape: its meshes' positions, UVs and faces.

    The same for two GLBs whose meshes are the same whatever their maps,
    so a painted project still fits a model that only changed texture.
    """
    document, binary = read(data)
    accessors = listed(document, "accessors")
    views = listed(document, "bufferViews")
    digest = hashlib.sha256(b"cashel shape 2")
    # Each list of numbers is read once however many parts share it, and all
    # of them together never read more than a few times the model's own size.
    known, room = {}, 4 * len(binary)
    sizes = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
    parts = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}

    def accessor(number):
        need(type(number) is int and 0 <= number < len(accessors), "The model's GLB is damaged.")
        if number not in known:
            known[number] = values(accessors[number])
        digest.update(known[number])

    def values(item):
        nonlocal room
        digest = hashlib.sha256()
        head = {key: item.get(key) for key in ("componentType", "type", "count", "normalized",
                                                "sparse", "byteOffset")}
        digest.update(json.dumps(head, sort_keys=True).encode())
        view = item.get("bufferView")
        if type(view) is not int or not 0 <= view < len(views) or views[view].get("buffer", 0) != 0:
            return digest.digest()
        size = sizes.get(item.get("componentType"), 0) * parts.get(item.get("type"), 0)
        count = item.get("count")
        start = views[view].get("byteOffset", 0) + item.get("byteOffset", 0)
        stride = views[view].get("byteStride") or size
        # glTF's own limits: a stride from the element's size to 252 bytes,
        # and no more elements than the binary holds.
        need(size > 0 and type(count) is int and 0 <= count <= len(binary) // size,
             "The model's GLB is damaged.")
        need(type(start) is int and start >= 0 and type(stride) is int and size <= stride <= 252
             and (count == 0 or start + stride * (count - 1) + size <= len(binary)),
             "The model's GLB is damaged.")
        room -= size * count
        need(room >= 0, "This model's parts read the same data too many times over. Export it again "
                        "from the app that made it.")
        if stride == size:
            digest.update(binary[start:start + size * count])
        else:
            for at in range(start, start + stride * count, stride):
                digest.update(binary[at:at + size])
        return digest.digest()

    for part in primitives(document):
        digest.update(b"part")
        for name in ("POSITION", "TEXCOORD_0"):
            if name in part["attributes"]:
                digest.update(name.encode())
                accessor(part["attributes"][name])
        if "indices" in part:
            digest.update(b"indices")
            accessor(part["indices"])
        extensions = part.get("extensions")
        if isinstance(extensions, dict) and extensions:
            digest.update(json.dumps(extensions, sort_keys=True).encode())
    return digest.hexdigest()
