"""Read a Spine export from one Studio picture's assigned local folder.

Format references: https://esotericsoftware.com/spine-json-format and
https://esotericsoftware.com/spine-atlas-format. All names in the exports
are data. Only Studio's picture ID determines which files this script opens.
"""

import base64
import json
import math
import os
from pathlib import Path
import re
import stat
import struct
import sys
import tempfile
import time


PLUGIN = "cashel.spine-bridge"
MIB = 1024 * 1024
MAX_PNG = 12 * MIB
INVALID = "Check the export and use standard Spine JSON with its matching PNG."
BAD_JOB = "Choose one PNG in Studio and start this tool again."
BAD_LINK = "Use regular local files and folders without links."
# Studio writes this file in the job's folder again every hour while it is open.
OPEN_MARK = ".studio-open"
MARK_QUIET = 90 * 60
SIMPLE_RIG = "Export an unconstrained rig with ordinary bone transforms."
SIMPLE_CLIP = "Export bone rotation, translation and scale tracks only."


class Problem(Exception):
    """A fixed message for the artist, with no text taken from the export."""


def check(ok, message=INVALID):
    if not ok:
        raise Problem(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        check(key not in result, "The export repeats a JSON field. Export it again.")
        result[key] = value
    return result


def mapping(value):
    check(isinstance(value, dict))
    return value


def parse(data):
    return mapping(json.loads(data.decode("utf-8-sig"), object_pairs_hook=unique,
                              parse_constant=lambda _: check(False)))


def number(value):
    check(type(value) in (int, float) and -1e7 <= value <= 1e7)
    return value


def pair(obj, x="x", y="y", default=0):
    return [number(obj.get(key, default)) for key in (x, y)]


def name(value):
    check(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9_ .-]{1,32}", value),
          "Give bones, slots and animations short names with up to 32 English letters, "
          "digits, spaces, dots, underscores or hyphens.")
    return value


def atlas(data, page, dimensions):
    """Read one untrimmed page. Treat the image name only as a consistency check."""
    if data is None:
        return None
    rows = data.decode("utf-8-sig").strip().splitlines()
    check(rows and rows[0].strip() == page, "Export the atlas and PNG under the picture ID.")
    sections = {None: {}}
    fields = sections[None]
    for row in rows[1:]:
        key, sep, values = row.strip().partition(":")
        check(key, "Pack all images onto a single atlas page.")
        if not sep:
            check(key not in sections, "Use unique atlas region names and disable indexes.")
            sections[key] = fields = {}
        else:
            check(key not in fields)
            fields[key] = values.strip()

    def ints(text):
        return tuple(int(v) for v in text.split(","))

    header = sections.pop(None)
    check(header.get("pma", "false") == "false", "Disable premultiplied alpha when packing.")
    if "size" in header:
        check(ints(header["size"]) == dimensions, "The PNG and atlas differ in size. Export both again.")
    result = {}
    for key, props in sections.items():
        check(props.get("rotate", "false") in ("false", "0") and props.get("index", "-1") == "-1",
              "Disable rotation and indexes when packing the atlas.")
        if "bounds" in props:
            x, y, width, height = ints(props["bounds"])
        else:
            x, y = ints(props["xy"])
            width, height = ints(props["size"])
        check(0 <= x < x + width <= dimensions[0] and 0 <= y < y + height <= dimensions[1],
              "An atlas region is outside its PNG. Export the whole page again.")
        check(("offsets" not in props or ints(props["offsets"]) == (0, 0, width, height))
              and ("orig" not in props or ints(props["orig"]) == (width, height))
              and ints(props.get("offset", "0,0")) == (0, 0),
              "Disable whitespace stripping when packing the atlas.")
        result[key] = (x, y, width, height)
    check(result)
    return result


def placement(part, parent):
    """Compose local scale, rotation and translation with the parent's setup pose."""
    x, y = pair(part)
    sx, sy = pair(part, "scaleX", "scaleY", 1)
    angle = math.radians(number(part.get("rotation", 0)))
    c, s = math.cos(angle), math.sin(angle)
    a, b, d, e, tx, ty = parent
    return (sx * (a*c + b*s), sy * (b*c - a*s),
            sx * (d*c + e*s), sy * (e*c - d*s),
            a*x + b*y + tx, d*x + e*y + ty)


def point(transform, x, y):
    a, b, d, e, tx, ty = transform
    return [number(a*x + b*y + tx), number(d*x + e*y + ty)]


def setup(source, units):
    check(isinstance(source, list) and 1 <= len(source) <= 256, "Use 1 to 256 bones.")
    bones, transforms = {}, {}
    for item in source:
        bone = name(mapping(item)["name"])
        parent = item.get("parent")
        check(bone not in bones and (parent in bones if bones else parent is None),
              "Export one root bone, then each parent before its children.")
        check(not item.get("skin") and pair(item, "shearX", "shearY") == [0, 0]
              and all(item.get(k, "normal") == "normal" for k in ("transform", "inherit")), SIMPLE_RIG)
        scale = pair(item, "scaleX", "scaleY", 1)
        check(all(.001 <= abs(s) <= 1000 for s in scale), SIMPLE_RIG)
        x, y = pair(item)
        bones[bone] = {"name": bone, "x": x / units, "y": y / units, "scale": scale,
                       "length": number(item.get("length", 0)) / units,
                       "rotation": number(item.get("rotation", 0))}
        if parent:
            bones[bone]["parent"] = parent
        basis = transforms.get(parent, (1 / units, 0, 0, 1 / units, 0, 0))
        transforms[bone] = placement(item, basis)
        for component in transforms[bone]:
            number(component)
    return bones, transforms


def weighted(raw, count, transforms):
    """Read each vertex's bone indices, local bind positions and influences."""
    names = list(transforms)
    vertices, weights = [], []
    cursor = 0
    for _ in range(count):
        size = raw[cursor]
        cursor += 1
        check(type(size) is int and 1 <= size <= 4, "Use at most four bones per mesh vertex.")
        influence = {}
        px = py = 0
        for _ in range(size):
            index, x, y, weight = raw[cursor:cursor + 4]
            cursor += 4
            check(type(index) is int and 0 <= index < len(names))
            key = names[index]
            check(key not in influence and 0 <= number(weight) <= 1)
            influence[key] = weight
            u, v = point(transforms[key], number(x), number(y))
            px += weight * u
            py += weight * v
        total = sum(influence.values())
        check(abs(total - 1) <= .01, "Normalize the vertex weights before exporting.")
        vertices.append([px / total, py / total])
        weights.append(influence)
    check(cursor == len(raw))
    return vertices, weights


def geometry(part, bone, transforms):
    transform = transforms[bone]
    kind = part.get("type", "region")
    if kind == "region":
        w = number(part["width"]) / 2
        h = number(part["height"]) / 2
        check(w > 0 and h > 0)
        matrix = placement(part, transform)
        xy = [point(matrix, x, y) for x, y in ((-w, h), (-w, -h), (w, -h), (w, h))]
        return {"bone": bone, "vertices": xy, "triangles": [0, 1, 2, 2, 3, 0]}, [0, 0, 0, 1, 1, 1, 1, 0]
    check(kind == "mesh", "Use image regions or meshes. Unlink linked meshes before exporting.")
    uvs, indices, raw = part["uvs"], part["triangles"], part["vertices"]
    check(all(isinstance(x, list) for x in (uvs, indices, raw)))
    count = len(uvs) // 2
    check(3 <= count <= 4096 and len(uvs) == 2 * count and 0 < len(indices) <= 8192 * 3
          and len(indices) % 3 == 0 and all(type(i) is int and 0 <= i < count for i in indices),
          "Check the exported mesh's vertices and triangles.")
    mesh = {"triangles": indices}
    if len(raw) == len(uvs):
        mesh["bone"] = bone
        mesh["vertices"] = [point(transform, number(x), number(y)) for x, y in zip(raw[::2], raw[1::2])]
    else:
        mesh["vertices"], mesh["weights"] = weighted(raw, count, transforms)
    return mesh, uvs


def opacity(obj):
    color = obj.get("color", "ffffffff")
    check(isinstance(color, str) and re.fullmatch(r"(?i)ffffff[0-9a-f]{2}", color),
          "Bake colour into the image before exporting. Only transparency is supported.")
    return int(color[-2:], 16) / 255


def pictures(doc, transforms, skin, regions, size):
    skins = {}
    check(isinstance(doc["skins"], list) and len(doc["skins"]) <= 256,
          "Include up to 256 skins in standard Spine JSON.")
    for entry in doc["skins"]:
        key = mapping(entry)["name"]
        check(isinstance(key, str) and key and key not in skins)
        skins[key] = mapping(entry.get("attachments", {}))
    check(skins, "Export a visible skin.")
    skin = skin or ("default" if "default" in skins else next(iter(skins)))
    check(skin in skins, "Check the skin name, including capitals.")
    meshes, seen, images = [], set(), set()
    corners = triangles = 0
    check(isinstance(doc["slots"], list) and len(doc["slots"]) <= 4096, "Use up to 4096 slots.")
    for slot in doc["slots"]:
        label, bone = name(mapping(slot)["name"]), slot["bone"]
        check(label not in seen and bone in transforms)
        seen.add(label)
        key = slot.get("attachment")
        if key is None:
            continue
        check(isinstance(key, str) and key)
        options = mapping(skins[skin].get(label, {}))
        default = mapping(skins.get("default", {}).get(label, {}))
        part = options.get(key, default.get(key))
        if part is None:
            check(any(key in mapping(other.get(label, {})) for other in skins.values()),
                  "An attachment is missing from the export. Check the skin and export again.")
            continue
        image = mapping(part).get("path", part.get("name", key))
        check(isinstance(image, str) and image)
        check(slot.get("blend", "normal") == "normal" and "dark" not in slot and "sequence" not in part,
              "Use normal blending and single images for the selected skin.")
        images.add(image)
        if regions is None:
            check(len(images) == 1, "Export a matching atlas for a skin with multiple images.")
            x, y, w, h = 0, 0, *size
        else:
            check(image in regions, "An image is missing from the atlas. Include the selected skin.")
            x, y, w, h = regions[image]
        mesh, uv = geometry(part, bone, transforms)
        corners += len(mesh["vertices"])
        triangles += len(mesh["triangles"]) // 3
        check(len(meshes) < 64 and corners <= 4096 and triangles <= 8192,
              "Use up to 64 visible slots, 4096 vertices and 8192 triangles per skin.")
        check(all(0 <= number(v) <= 1 for v in uv), "Keep texture coordinates within the image.")
        mesh.update(name=label, opacity=opacity(slot) * opacity(part),
                    uvs=[[(x + u*w) / size[0], (y + v*h) / size[1]] for u, v in zip(uv[::2], uv[1::2])])
        meshes.append(mesh)
    check(meshes, "Show at least one image or mesh in the skin's setup pose.")
    return meshes


def easing(entry, here, following, modern):
    curve = entry.get("curve", "linear")
    if curve == "linear":
        return ""
    if curve == "stepped":
        return "step-end"
    if not modern and type(curve) in (int, float):
        curve = [curve, entry.get("c2", 0), entry.get("c3", 1), entry.get("c4", 1)]
    reason = "Use linear, stepped or matching Bézier curves for both axes."
    check(isinstance(curve, list) and following is not None, reason)
    start, values = here
    end, targets = following
    check(len(curve) == 4 or (modern and len(curve) == 4 * len(values)), reason)
    controls = None
    for i in range(0, len(curve), 4):
        a, b, c, d = (number(v) for v in curve[i:i+4])
        # Spine 4 exports control points in the timeline's seconds and values.
        if modern:
            first, last = values[i // 4], targets[i // 4]
            if first == last:
                check(first == b == d, reason)
                continue
            a, c = (a - start) / (end - start), (c - start) / (end - start)
            b, d = (b - first) / (last - first), (d - first) / (last - first)
        check(0 <= a <= 1 and 0 <= c <= 1, reason)
        points = [number(v) for v in (a, b, c, d)]
        if controls is not None:
            check(all(abs(x-y) <= .0001 for x, y in zip(controls, points)), reason)
        controls = points
    if controls is None:
        return ""
    return "cubic-bezier(" + ",".join(f"{v:.8g}" for v in controls) + ")"


def paired(timelines):
    """Combine separate X and Y keys only when a single track can preserve them."""
    tracks = mapping(timelines).copy()
    for kind in ("translate", "scale"):
        x = tracks.pop(kind + "x", None)
        y = tracks.pop(kind + "y", None)
        check((x is not None or kind + "x" not in timelines)
              and (y is not None or kind + "y" not in timelines))
        if x is None and y is None:
            continue
        check(kind not in tracks)
        keys = x if x is not None else y
        check(isinstance(keys, list) and 0 < len(keys) <= 512)
        frames = []
        default = 1 if kind == "scale" else 0
        for i, frame in enumerate(keys):
            t = mapping(frame).get("time", 0)
            combined = {"time": t}
            curves = []
            for axis, items in (("x", x), ("y", y)):
                if items is None:
                    continue
                check(isinstance(items, list) and len(items) == len(keys)
                      and mapping(items[i]).get("time", 0) == t,
                      "Give both axes the same key times or turn off Separate in Spine.")
                combined[axis] = number(items[i].get("value", default))
                curves.append(items[i].get("curve", "linear"))
            if all(isinstance(c, list) and len(c) == 4 for c in curves):
                # Curve control points use the key's units. Keep one
                # set per axis, holding a missing X at its default.
                if x is None:
                    curves.insert(0, [t, default, t, default])
                combined["curve"] = [v for curve in curves for v in curve]
            else:
                check(curves[0] == curves[-1], "Use matching interpolation for both axes.")
                combined["curve"] = curves[0]
            frames.append(combined)
        tracks[kind] = frames
    return tracks


def clip(source, bones, units, modern):
    check(mapping(source).keys() <= {"bones"}, SIMPLE_CLIP)
    frames = {}

    def put(seconds, curve, key, value):
        frame = frames.setdefault((seconds, curve), {})
        check(len(frames) <= 512, "Simplify the animation to at most 512 keyframes.")
        frame[key] = value

    for label, timelines in mapping(source["bones"]).items():
        check(label in bones, "An animation uses an unknown bone.")
        rest = bones[label]
        for track, keys in paired(timelines).items():
            check(track in ("rotate", "translate", "scale"), SIMPLE_CLIP)
            check(isinstance(keys, list) and 0 < len(keys) <= 512)
            prepared = []
            for entry in keys:
                t = number(mapping(entry).get("time", 0))
                check(0 <= t <= 3600 and (not prepared or prepared[-1][0] < t),
                      "Use increasing key times in a clip of up to one hour.")
                if track == "rotate":
                    raw = [number(entry.get("value", entry.get("angle", 0)))]
                else:
                    raw = pair(entry, default=1 if track == "scale" else 0)
                prepared.append((t, raw))

            channel, initial = {
                "rotate": ("rotation", rest["rotation"]),
                "translate": ("position", pair(rest)),
                "scale": ("scale", rest["scale"]),
            }[track]
            key = f"{label}.{channel}"
            if prepared[0][0] > 0:
                put(0, "step-end", key, initial)
            for i, (seconds, raw) in enumerate(prepared):
                if track == "rotate":
                    value = initial + raw[0]
                elif track == "translate":
                    value = [a + b / units for a, b in zip(initial, raw)]
                else:
                    value = [number(a * b) for a, b in zip(initial, raw)]
                following = prepared[i+1] if i+1 < len(keys) else None
                curve = easing(keys[i], prepared[i], following, modern)
                put(seconds, curve, key, value)

    check(frames, SIMPLE_CLIP)
    duration = max(frames)[0] or 1
    output = []
    for (seconds, curve), frame in sorted(frames.items()):
        frame["offset"] = seconds / duration
        if curve:
            frame["easing"] = curve
        output.append(frame)
    return {"duration": duration, "iterations": "Infinity", "keyframes": output}


def dimensions(png):
    reason = "Export a complete single PNG page."
    check(png[:16] == b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
          and png.endswith(b"\x00\x00\x00\x00IEND\xaeB\x60\x82"), reason)
    size = struct.unpack(">II", png[16:24])
    check(min(size) > 0 and max(size) <= 32767 and math.prod(size) <= 67108864, reason)
    return size


def encode(data):
    return json.dumps(data, allow_nan=False, separators=(",", ":")).encode("ascii")


def convert(data, sheet, png, filename, options):
    doc = parse(data)
    version = mapping(doc.get("skeleton", {})).get("spine", "4")
    check(isinstance(version, str) and re.fullmatch(r"(3\.8|4)(\.\d+)*", version),
          "Export Spine 3.8 or 4.x JSON.")
    check(not any(doc.get(k) for k in ("ik", "transform", "path", "physics", "constraints")), SIMPLE_RIG)
    size = dimensions(png)
    regions = atlas(sheet, filename, size)
    units = options.get("pixels_per_tile", 100)
    check(1 <= number(units) <= 10000, "Use 1 to 10000 pixels per tile.")
    bones, transforms = setup(doc["bones"], units)
    meshes = pictures(doc, transforms, options.get("skin"), regions, size)
    animations = mapping(doc.get("animations", {}))
    check(1 <= len(animations) <= 64, "Include 1 to 64 animations in the export.")
    first = options.get("animation", next(iter(animations)))
    check(first in animations, "Check the animation name, including capitals.")
    skeleton = {"bones": list(bones.values()), "meshes": meshes, "animations": {}}
    for label, source in animations.items():
        skeleton["animations"][name(label)] = clip(source, bones, units, version.startswith("4"))
    check(len(encode(skeleton)) <= 262144, "Simplify the rig and animations to fit 256 KiB.")
    output = encode({"skeleton": encode(skeleton).decode("utf-8"), "animation": first,
                     "png": base64.b64encode(png).decode("ascii")})
    check(len(output) <= 16 * MIB, "Use a smaller PNG to fit the 16 MiB import limit.")
    return output


def directory(path):
    info = path.lstat()
    check(stat.S_ISDIR(info.st_mode) and not reparse(info), BAD_LINK)


def exact_folder(path):
    # Reject an alias on case-insensitive volumes, including work folders
    # made by a previous version for another game or picture.
    with os.scandir(path.parent) as entries:
        for i, entry in enumerate(entries):
            if i >= 16384:
                break
            if entry.name == path.name:
                return
    raise Problem("Check the exact spelling of the game and picture folders.")


def reparse(info):
    return getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT


def stamp(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    check(stat.S_ISREG(info.st_mode) and not reparse(info) and info.st_nlink == 1, BAD_LINK)
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def read(path, limit):
    before = stamp(path)
    check(before, "Export the JSON and PNG under the picture ID, with the atlas if packed.")
    check(before[2] <= limit, "Use a smaller export. See the file limits in the Bridge for Spine guide.")
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    with os.fdopen(os.open(path, flags | getattr(os, "O_BINARY", 0)), "rb") as stream:
        info = os.fstat(stream.fileno())
        check((info.st_dev, info.st_ino) == before[:2] and stat.S_ISREG(info.st_mode), BAD_LINK)
        data = stream.read(limit + 1)
    check(len(data) == before[2] and stamp(path) == before, "Export in progress. Retry when it finishes.")
    return data


def publish(path, data):
    """Never open a previous file for writing. Studio sees only complete results."""
    directory(path.parent)
    stamp(path)
    descriptor, temp = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(data)
        os.replace(temp, path)
    finally:
        Path(temp).unlink(missing_ok=True)


def identifier(value):
    check(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", value)
          and not re.fullmatch(r"(?i)con|prn|aux|nul|com\d|lpt\d", value), BAD_JOB)
    return value


class StudioOpen:
    """Whether Studio still follows this job. A program's parent tells that on
    a Mac or Linux. On Windows it doesn't, so the file Studio writes again
    every hour does. The wait is counted while this computer is awake."""

    def __init__(self, job):
        self.mark = job / OPEN_MARK
        self.written = self.when()
        self.since = time.monotonic()

    def when(self):
        try:
            return self.mark.stat().st_mtime_ns
        except OSError:
            return None

    def quiet(self):
        written = self.when()
        if written != self.written:
            self.written, self.since = written, time.monotonic()
        return written is not None and time.monotonic() - self.since > MARK_QUIET


class Export:
    def __init__(self, job):
        self.job = job
        self.root = job.parent.parent
        self.check_job()
        spec = parse(read(job / "job.json", 2 * MIB))
        game = identifier(spec["game"])
        self.watch = spec["tool"] == "watch_spine"
        check(spec["layout"] == 1 and spec["job"] == job.name and spec["plugin"] == PLUGIN
              and spec["tool"] in ("watch_spine", "import_spine")
              and spec["way"] == ("open" if self.watch else "job")
              and isinstance(spec["objects"], list) and len(spec["objects"]) == 1, BAD_JOB)
        item = mapping(spec["objects"][0])
        self.asset = identifier(item["asset"])
        self.options = mapping(spec["arguments"])
        check(self.options.keys() <= {"asset", "skin", "animation", "pixels_per_tile"}
              and self.options.get("asset", self.asset) == self.asset, BAD_JOB)
        for option in ("skin", "animation"):
            if option in self.options:
                value = self.options[option]
                check(isinstance(value, str) and 0 < len(value) <= 256, BAD_JOB)
        check(item["kind"] == "image" and item["link"] == f"{game}/{self.asset}"
              and item["file"] == f"out/{self.asset}.png"
              and item["back"] == f"back/{self.asset}.rig", BAD_JOB)
        work = self.root / "work" / PLUGIN / game
        check(Path(spec["work"]) == work, BAD_JOB)
        self.folder = work / self.asset
        self.check_work(create=True)
        self.marker = self.folder / "WATCHING.txt"
        self.status = self.folder / "Status.txt"
        self.files = [self.folder / (self.asset + suffix) for suffix in (".json", ".atlas", ".png")]
        self.output = job / item["back"]
        self.ticket = f"Delete this file to stop watching Spine exports.\n{job.name}\n".encode()
        picture = read(job / item["file"], MAX_PNG)
        dimensions(picture)
        publish(self.folder / "Studio Source.png", picture)

    def check_job(self):
        for path in (self.root, self.job.parent, self.job, self.job / "out", self.job / "back"):
            directory(path)

    def check_work(self, create=False):
        for path in (self.root, self.folder.parents[2], self.folder.parents[1], self.folder.parent):
            directory(path)
        if create:
            exact_folder(self.folder.parent)
            self.folder.mkdir(exist_ok=True)
            exact_folder(self.folder)
        directory(self.folder)

    def snapshot(self):
        self.check_work()
        return tuple(stamp(path) for path in self.files)

    def active(self):
        self.check_work()
        return stamp(self.marker) and read(self.marker, 256) == self.ticket

    def send(self, state):
        doc, atlas_path, page = self.files
        payload = convert(read(doc, 2 * MIB), read(atlas_path, MIB) if state[1] else None,
                          read(page, MAX_PNG), page.name, self.options)
        check(state == self.snapshot(), "Export in progress. Retry once it finishes.")
        self.check_job()
        if not self.watch or self.active():
            publish(self.output, payload)

    def run(self):
        if not self.watch:
            if stamp(self.marker):
                self.marker.unlink()
            self.send(self.snapshot())
            publish(self.job / "said.json", encode({"says": "Read the Spine skin and animations."}))
            return

        # Existing exports may be older than Studio's copy. Only a new JSON
        # export starts a change. The page and atlas may finish writing later.
        parent = os.getppid()
        deadline = time.monotonic() + 8 * 3600
        original_json = self.snapshot()[0]
        started = False
        previous = attempted = None
        status = "Waiting for a new JSON export from Spine."
        publish(self.status, (status + "\n").encode())
        publish(self.marker, self.ticket)
        ended = "Stopped watching Spine exports."
        studio = StudioOpen(self.job)
        while time.monotonic() < deadline:
            time.sleep(.5)
            if os.getppid() != parent or not self.job.is_dir() or not self.active():
                break
            if studio.quiet():
                ended = "Studio closed or stopped following this watch. Start it again from Studio."
                break
            try:
                state = self.snapshot()
                started = started or bool(state[0] and state[0] != original_json)
                if not started or not state[0] or attempted == state or previous != state:
                    previous = state
                    continue
                attempted = state
                self.send(state)
                message = "Sent to Studio. Check that Studio accepted this export."
            except INPUT_ERRORS as error:
                message = reason(error)
            if self.active() and message != status:
                publish(self.status, (message + "\n").encode())
                status = message
        if self.active():
            self.marker.unlink()
            publish(self.status, (ended + "\n").encode())


INPUT_ERRORS = (Problem, ValueError, TypeError, KeyError, IndexError, RecursionError,
                ArithmeticError, OSError, struct.error)


def reason(error):
    if isinstance(error, Problem):
        return str(error)
    if isinstance(error, OSError):
        return "Check file access in the export folder and try again."
    return INVALID


def main():
    try:
        check(len(sys.argv) == 2, BAD_JOB)
        job = Path(sys.argv[1])
        check(job.is_absolute() and ".." not in job.parts and job.parent.name == "jobs"
              and re.fullmatch(r"[a-f0-9]{24}", job.name)
              and job == Path(os.environ.get("CASHEL_BRIDGE_JOB", "")), BAD_JOB)
        try:
            Export(job).run()
        except INPUT_ERRORS as error:
            for place in (job.parent.parent, job.parent, job):
                directory(place)
            publish(job / "said.json", encode({"problem": reason(error)}))
            raise
    except INPUT_ERRORS as error:
        sys.exit(reason(error))


if __name__ == "__main__":
    main()
