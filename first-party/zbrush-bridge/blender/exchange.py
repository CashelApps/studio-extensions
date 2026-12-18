# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.zbrush-bridge.txt.
"""Geometry-only exchange between two independently approved applications."""

from contextlib import contextmanager
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import struct
import tempfile

PLUGIN = "cashel.zbrush-bridge"
MAX_BYTES = 192 * 1024 * 1024
MAX_FACES = 2_000_000
BAD_JOB = "Select one model and start the tool again from Studio."
BAD_MODEL = "Choose a static GLB with embedded geometry and ordinary triangles."
BAD_SCULPT = "Export one visible sculpt with triangles or quads and no more than two million triangles."
STALE = "No saved sculpt matches this version. Open it in ZBrush and choose Keep sculpt for bake."


class Problem(Exception):
    """Safe to show in either app."""


def check(ok, message=BAD_JOB):
    if not ok:
        raise Problem(message)


def safe(path):
    check(path.is_absolute() and path.resolve() == path and not path.is_symlink())
    if path.exists():
        check(path.is_file() and path.stat().st_nlink == 1)
    return path


def read(path, limit=MAX_BYTES):
    check(safe(path).is_file() and path.stat().st_size <= limit)
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    check(0 < len(data) <= limit)
    return data


def write(path, data):
    temp = tempfile.NamedTemporaryFile(dir=safe(path).parent, delete=False)
    try:
        with temp:
            temp.write(data)
        os.replace(temp.name, safe(path))
    finally:
        Path(temp.name).unlink(missing_ok=True)


class Job:
    """Bind the kept high-resolution mesh to a specific asset and GLB revision."""

    def __init__(self, folder, editing):
        self.folder = folder
        check(folder.parent.name == "jobs" and re.fullmatch("[a-f0-9]{24}", folder.name))
        job = json.loads(read(folder / "job.json", 2 * 1024 * 1024))
        check(type(job.get("layout")) is int and job["layout"] == 1)
        check(job["job"] == folder.name and job["plugin"] == PLUGIN)
        self.tool = job["tool"]
        if editing:
            check(job["way"] == "open" and self.tool == "sculpt_in_zbrush")
        else:
            check(job["way"] == "job" and self.tool in ("decimate_sculpt", "remesh_sculpt", "export_sculpt"))
        check(len(job["objects"]) == 1)
        obj = job["objects"][0]
        game, asset = job["game"], obj["asset"]
        for name in (game, asset):
            check(re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", name))
            check(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", name, re.I))
        check(obj["kind"] == "model" and obj["link"] == f"{game}/{asset}")
        check(obj["file"] == f"out/{asset}.glb" and obj["back"] == f"back/{asset}.glb")
        self.args = job["arguments"]
        check(isinstance(self.args, dict) and self.args.get("asset", asset) == asset)
        allowed = {"asset"}
        if self.tool != "export_sculpt" and not editing:
            allowed.update({"keep", "resolution"})
        if self.tool == "remesh_sculpt":
            allowed.add("cells")
        check(self.args.keys() <= allowed)
        self.work = folder.parent.parent / "work" / PLUGIN / game
        check(Path(job["work"]).is_absolute() and Path(job["work"]).resolve() == self.work)
        check(self.work.is_dir() and self.work.resolve() == self.work)
        self.back = safe(folder / obj["back"])
        check(self.back.parent.is_dir())
        self.model = read(folder / obj["file"])
        self.link = sha256(obj["link"].encode()).hexdigest()
        self.key = self.work / (self.link + ".json")
        self.revision = sha256(self.model).hexdigest()
        self.sent = [self.revision]
        self.state = self.stored_state()
        self.previous = self.state["digest"] if self.revision in self.state.get("versions", []) else None

    def stored_state(self):
        if not safe(self.key).exists():
            return {}
        state = json.loads(read(self.key, 1024))
        check(type(state["slot"]) is int and state["slot"] in (0, 1), STALE)
        check(isinstance(state["versions"], list) and 1 <= len(state["versions"]) <= 3, STALE)
        for value in [state["digest"], *state["versions"]]:
            check(re.fullmatch("[a-f0-9]{64}", value), STALE)
        return state

    def copy_path(self, slot):
        return self.work / f"{self.link}.{slot}.glb"

    def sculpt(self):
        check(self.previous and self.state == self.stored_state(), STALE)
        data = read(self.copy_path(self.state["slot"]))
        check(sha256(data).hexdigest() == self.previous, STALE)
        return data

    @contextmanager
    def updating(self):
        # A file lock expires with the process, including a timed-out bake.
        # Compare inside the lock to reject older windows and stale jobs.
        path = self.work / (self.link + ".lock")
        with safe(path).open("a+b") as lock:
            try:
                if os.name == "nt":
                    import msvcrt
                    lock.seek(0)
                    msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError:
                raise Problem("Another sculpt update is running. Wait for it to finish.") from None
            check(self.stored_state() == self.state, STALE)
            yield

    def commit(self, state, result):
        # Keep the source, most recent return and its predecessor for Undo.
        # A local save for baking leaves the current Studio version alone.
        sent = self.sent[:]
        if result is not None:
            digest = sha256(result).hexdigest()
            if sent[-1] != digest:
                sent = [sent[-1], digest]
        state["versions"] = list(dict.fromkeys([state["versions"][0], *sent]))
        write(self.key, json.dumps(state).encode())
        self.state = state
        self.previous = state["digest"]
        if result is not None:
            write(self.back, result)
        self.sent = sent

    def save(self, data, publish):
        # Rotate two slots, always writing the inactive file before switching
        # the small record. A failed transfer cannot destroy the active copy.
        with self.updating():
            slot = 1 - self.state.get("slot", 1)
            write(self.copy_path(slot), data)
            self.commit({"slot": slot, "digest": sha256(data).hexdigest(),
                         "versions": [self.revision]}, data if publish else None)

    def publish(self, data):
        check(self.previous, STALE)
        with self.updating():
            self.commit(dict(self.state), data)


def folder():
    source = Path(os.environ["CASHEL_BRIDGE_JOB"])
    check(source.is_absolute() and source.is_dir())
    return source.resolve()


def header(data):
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s", data)
    check((magic, version, size, kind) == (b"glTF", 2, len(data), b"JSON"), BAD_MODEL)
    check(0 < length <= 16 * 1024 * 1024 and length % 4 == 0, BAD_MODEL)
    doc = json.loads(data[20:20 + length])
    count, kind = struct.unpack_from("<I4s", data, 20 + length)
    check(kind == b"BIN\0" and length + count + 28 == size, BAD_MODEL)
    check(len(doc["buffers"]) == 1 and "uri" not in doc["buffers"][0], BAD_MODEL)
    check(all("uri" not in image for image in doc.get("images", [])), BAD_MODEL)
    return doc, memoryview(data)[28 + length:]


def integer(value, minimum=0):
    check(type(value) is int and value >= minimum, BAD_MODEL)
    return value


def accessor(doc, binary, number, positions):
    item = doc["accessors"][integer(number)]
    check("sparse" not in item and not item.get("normalized"), BAD_MODEL)
    check(item["type"] == ("VEC3" if positions else "SCALAR"), BAD_MODEL)
    fmt = ({5126: "<3f"} if positions else {5121: "<B", 5123: "<H", 5125: "<I"}).get(item["componentType"])
    check(fmt, BAD_MODEL)
    values = struct.Struct(fmt)
    view = doc["bufferViews"][integer(item["bufferView"])]
    check(view["buffer"] == 0 and not view.get("extensions"), BAD_MODEL)
    start = integer(view.get("byteOffset", 0))
    end = start + integer(view["byteLength"])
    start += integer(item.get("byteOffset", 0))
    count = integer(item["count"], 1)
    stride = integer(view.get("byteStride", values.size), values.size)
    check(start + stride * (count - 1) + values.size <= end <= len(binary), BAD_MODEL)
    return count, (values.unpack_from(binary, start + i * stride) for i in range(count))


def matrix(node):
    """Affine glTF transform in row order, including negative scales."""
    if "matrix" in node:
        m = node["matrix"]
        check(len(m) == 16 and m[3::4] == [0, 0, 0, 1], BAD_MODEL)
        result = [m[i::4] for i in range(3)]
    else:
        x, y, z, w = node.get("rotation", [0, 0, 0, 1])
        sx, sy, sz = node.get("scale", [1, 1, 1])
        u, v, t = node.get("translation", [0, 0, 0])
        check(abs(x*x + y*y + z*z + w*w - 1) < 0.001, BAD_MODEL)
        result = [
            [(1-2*(y*y+z*z))*sx, 2*(x*y-z*w)*sy, 2*(x*z+y*w)*sz, u],
            [2*(x*y+z*w)*sx, (1-2*(x*x+z*z))*sy, 2*(y*z-x*w)*sz, v],
            [2*(x*z-y*w)*sx, 2*(y*z+x*w)*sy, (1-2*(x*x+y*y))*sz, t],
        ]
    check(all(math.isfinite(n) for row in result for n in row), BAD_MODEL)
    return result + [[0, 0, 0, 1]]


def write_obj(data, stream):
    """Flatten the active glTF scene into numeric OBJ records only."""
    doc, binary = header(data)
    check(not any(doc.get(name) for name in ("skins", "animations", "extensionsRequired")), BAD_MODEL)
    scene = doc["scenes"][integer(doc.get("scene", 0))]
    check(len(scene["nodes"]) <= len(doc["nodes"]) <= 65_536, BAD_MODEL)
    stack = [(index, matrix({})) for index in scene["nodes"]]
    seen = set()
    points = faces = 0
    while stack:
        index, parent = stack.pop()
        node = doc["nodes"][integer(index)]
        check(index not in seen and "skin" not in node and not node.get("extensions"), BAD_MODEL)
        seen.add(index)
        local = matrix(node)
        world = [[sum(x*y for x, y in zip(row, col)) for col in zip(*local)] for row in parent]
        children = node.get("children", [])
        check(len(children) + len(stack) + len(seen) <= len(doc["nodes"]), BAD_MODEL)
        stack.extend((child, world) for child in children)
        if "mesh" not in node:
            continue
        a, b, c, _ = world[0]
        d, e, f, _ = world[1]
        g, h, i, _ = world[2]
        det = a*(e*i-f*h) - b*(d*i-f*g) + c*(d*h-e*g)
        check(math.isfinite(det) and det != 0, BAD_MODEL)
        for part in doc["meshes"][integer(node["mesh"])]["primitives"]:
            check(part.get("mode", 4) == 4 and not part.get("targets"), BAD_MODEL)
            count, vertices = accessor(doc, binary, part["attributes"]["POSITION"], True)
            check(points + count <= MAX_FACES * 3, BAD_SCULPT)
            for x, y, z in vertices:
                coords = tuple(a*x + b*y + c*z + t for a, b, c, t in world[:3])
                check(all(abs(n) < 1e12 for n in coords), BAD_MODEL)
                stream.write("v %.9g %.9g %.9g\n" % coords)
            if "indices" in part:
                total, indices = accessor(doc, binary, part["indices"], False)
                numbers = (n for n, in indices)
            else:
                total, numbers = count, iter(range(count))
            faces += total // 3
            check(total % 3 == 0 and faces <= MAX_FACES, BAD_SCULPT)
            for p, q, r in zip(numbers, numbers, numbers):
                check(max(p, q, r) < count, BAD_MODEL)
                if det < 0:
                    q, r = r, q
                stream.write(f"f {points+p+1} {points+q+1} {points+r+1}\n")
            points += count
    check(faces, BAD_MODEL)


def from_obj(path):
    """Triangulate the active subtool. Never follow material or file references."""
    check(safe(path).is_file() and path.stat().st_size <= 512 * 1024 * 1024, BAD_SCULPT)
    positions = bytearray()
    indices = bytearray()
    low, high = [math.inf] * 3, [-math.inf] * 3
    with path.open("rb") as stream:
        while line := stream.readline(4097):
            check(len(line) <= 4096, BAD_SCULPT)
            parts = line.split()
            if not parts:
                continue
            if parts[0] == b"v":
                values = tuple(map(float, parts[1:4]))
                check(len(values) == 3 and all(abs(v) < 1e12 for v in values), BAD_SCULPT)
                positions.extend(struct.pack("<3f", *values))
                check(len(positions) <= MAX_FACES * 36, BAD_SCULPT)
                low, high = list(map(min, low, values)), list(map(max, high, values))
            elif parts[0] == b"f":
                face = [int(value.split(b"/", 1)[0]) - 1 for value in parts[1:]]
                check(len(face) in (3, 4) and len(set(face)) == len(face), BAD_SCULPT)
                check(min(face) >= 0 and max(face) < len(positions) // 12, BAD_SCULPT)
                for n in range(1, len(face) - 1):
                    indices.extend(struct.pack("<3I", face[0], face[n], face[n + 1]))
                check(len(indices) <= MAX_FACES * 12, BAD_SCULPT)
    check(indices, BAD_SCULPT)
    size = len(positions) + len(indices)
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0}], "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}],
        "buffers": [{"byteLength": size}],
        "bufferViews": [{"buffer": 0, "byteLength": len(positions)},
                        {"buffer": 0, "byteOffset": len(positions), "byteLength": len(indices)}],
        "accessors": [{"bufferView": 0, "componentType": 5126, "type": "VEC3",
                       "count": len(positions) // 12, "min": low, "max": high},
                      {"bufferView": 1, "componentType": 5125, "type": "SCALAR", "count": len(indices) // 4}],
    }
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    return b"".join([struct.pack("<4sIII4s", b"glTF", 2, 28 + len(text) + size, len(text), b"JSON"),
                     text, struct.pack("<I4s", size, b"BIN\0"), positions, indices])
