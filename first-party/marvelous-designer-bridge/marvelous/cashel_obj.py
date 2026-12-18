# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""Write a body as OBJ for Marvelous Designer, and read the clothes it exports.

Written from scratch by Cashel from the plain OBJ and MTL text formats.
Marvelous Designer works in millimetres, so a body goes out in
millimetres; the clothes are measured against the body Marvelous Designer
exports with them, so its units and place never matter.
"""

import math
import os

from cashel_job import Problem, checked, require

MOST_OBJ = 1024 * 1024 * 1024
MOST_PICTURE = 64 * 1024 * 1024
PNG = b"\x89PNG\r\n\x1a\n"
JPEG = b"\xff\xd8\xff"
UNREADABLE = "Marvelous Designer's export couldn't be read. Try sending again."


def write_body(path, points, triangles, millimetres=1000.0):
    """The body as one OBJ object, in millimetres, Y up as in glTF."""
    lines = ["# Cashel character body, millimetres, Y up", "o Cashel_body"]
    lines += ["v %.4f %.4f %.4f" % (x * millimetres, y * millimetres, z * millimetres) for x, y, z in points]
    lines += ["f %d %d %d" % (a + 1, b + 1, c + 1) for a, b, c in triangles]
    with open(checked(path), "w", encoding="utf-8", newline="\n") as file:
        file.write("\n".join(lines) + "\n")


def _numbers(parts, count):
    try:
        values = tuple(float(v) for v in parts[:count])
    except ValueError:
        raise Problem(UNREADABLE)
    require(len(values) == count and all(math.isfinite(v) for v in values), UNREADABLE)
    return values


def _index(text, size):
    try:
        n = int(text)
    except ValueError:
        raise Problem(UNREADABLE)
    n = n - 1 if n > 0 else size + n
    require(0 <= n < size, UNREADABLE)
    return n


def read_points(path):
    """Only the points of an OBJ: enough to measure the body it holds."""
    points = []
    with open(checked(path), "r", encoding="utf-8", errors="replace") as file:
        for line in file:
            if line.startswith("v "):
                points.append(_numbers(line.split()[1:], 3))
    require(points, "Marvelous Designer exported no body. Keep the character in the scene, then send again.")
    return points


def read_materials(folder, name):
    """Each MTL material's colour and picture, by name."""
    out = {}
    if not name:
        return out
    path = os.path.join(folder, os.path.basename(name.replace("\\", "/")))
    if not os.path.isfile(path) or os.path.islink(path):
        return out
    current = None
    with open(checked(path), "r", encoding="utf-8", errors="replace") as file:
        for line in file:
            parts = line.strip().split(None, 1)
            if not parts:
                continue
            key, rest = parts[0], (parts[1] if len(parts) > 1 else "")
            if key == "newmtl":
                current = out.setdefault(rest.strip(), {"colour": [0.8, 0.8, 0.8, 1.0], "picture": None})
            elif current is None:
                continue
            elif key == "Kd":
                r, g, b = _numbers(rest.split(), 3)
                current["colour"][:3] = [min(max(v, 0.0), 1.0) for v in (r, g, b)]
            elif key == "d":
                current["colour"][3] = min(max(_numbers(rest.split(), 1)[0], 0.0), 1.0)
            elif key == "Tr":
                current["colour"][3] = 1.0 - min(max(_numbers(rest.split(), 1)[0], 0.0), 1.0)
            elif key == "map_Kd":
                # A file name may have spaces; options (-s 1 1 1 ...) put it last.
                words = rest.split()
                current["picture"] = picture(folder, words[-1] if words and words[0].startswith("-") else rest.strip())
    return out


def picture(folder, name):
    """A picture beside the OBJ, as (bytes, mime), or None.

    Only a PNG or JPEG file directly in the export folder is read: an MTL
    can't point the bridge at any other file on the computer.
    """
    name = os.path.basename(name.replace("\\", "/"))
    if not name or name in (".", ".."):
        return None
    path = os.path.join(folder, name)
    if not os.path.isfile(path) or os.path.islink(path):
        return None
    if os.path.getsize(path) > MOST_PICTURE:
        return None
    with open(checked(path), "rb") as file:
        data = file.read()
    if data.startswith(PNG):
        return data, "image/png"
    if data.startswith(JPEG):
        return data, "image/jpeg"
    return None


def read_clothes(path):
    """The clothes in an OBJ, one piece per material: points, uvs, normals and triangles."""
    require(os.path.getsize(checked(path)) <= MOST_OBJ, "The clothes are too detailed to send. Raise the particle distance, then send again.")
    points, uvs, normals = [], [], []
    pieces = {}
    order = []
    library = None
    material = "Clothes"
    with open(path, "r", encoding="utf-8", errors="replace") as file:
        for line in file:
            parts = line.split()
            if not parts:
                continue
            key = parts[0]
            if key == "v":
                points.append(_numbers(parts[1:], 3))
            elif key == "vt":
                uvs.append(_numbers(parts[1:], 2))
            elif key == "vn":
                normals.append(_numbers(parts[1:], 3))
            elif key == "mtllib" and len(parts) > 1:
                library = line.split(None, 1)[1].strip()
            elif key == "usemtl" and len(parts) > 1:
                material = line.split(None, 1)[1].strip()[:256] or "Clothes"
            elif key == "f":
                require(len(parts) >= 4, UNREADABLE)
                corners = []
                for corner in parts[1:]:
                    fields = corner.split("/")
                    v = _index(fields[0], len(points))
                    t = _index(fields[1], len(uvs)) if len(fields) > 1 and fields[1] else None
                    n = _index(fields[2], len(normals)) if len(fields) > 2 and fields[2] else None
                    corners.append((v, t, n))
                if material not in pieces:
                    pieces[material] = []
                    order.append(material)
                for k in range(1, len(corners) - 1):
                    pieces[material].append((corners[0], corners[k], corners[k + 1]))
    require(order, "There are no clothes to send. Make or open a garment in Marvelous Designer, then send again.")
    materials = read_materials(os.path.dirname(path), library)
    out = []
    for name in order:
        lookup = {}
        piece = {"name": name[:64], "points": [], "uvs": [], "normals": [], "triangles": [],
                 "colour": tuple(materials.get(name, {}).get("colour", (0.8, 0.8, 0.8, 1.0))),
                 "picture": materials.get(name, {}).get("picture")}
        any_uv = False
        for triangle in pieces[name]:
            ids = []
            for corner in triangle:
                if corner not in lookup:
                    lookup[corner] = len(piece["points"])
                    v, t, n = corner
                    piece["points"].append(points[v])
                    if t is not None:
                        any_uv = True
                        u, w = uvs[t]
                        piece["uvs"].append((u, 1.0 - w))
                    else:
                        piece["uvs"].append((0.0, 0.0))
                    piece["normals"].append(normals[n] if n is not None else None)
                ids.append(lookup[corner])
            piece["triangles"].append(tuple(ids))
        if not any_uv:
            piece["uvs"] = None
            piece["picture"] = None
        out.append(piece)
    return out
