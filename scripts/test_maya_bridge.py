"""Tests for the Bridge for Maya, run with Maya's Python modules stood in.

The stand-in (maya_standin.py) keeps a scene in memory with Maya's own
conventions, so these tests prove the bridge's own code: its GLB reader and
writer, the job checks, the bone matcher, the scene it builds and reads in
Maya, and each tool end to end through its job folder. A run against real
Maya is the Mac job in the engine repository.
"""

import hashlib
import json
import math
import os
from pathlib import Path
import random
import re
import runpy
import shutil
import struct
import sys
import tempfile
import types
import unittest
import unittest.mock

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = ROOT / "first-party" / "maya-bridge"
SCRIPTS = PLUGIN / "maya"
# The plug-in's folder is checked file by file, so leave no compiled copies in it.
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from own_modules import OwnModules  # noqa: E402

OWN = OwnModules(SCRIPTS)
setUpModule, tearDownModule = OWN.set_up, OWN.leave
with OWN:
    import cashel_bones as bones
    import cashel_glb as glb
    import cashel_job as job
    import cashel_maths as maths
    import maya_standin as standin
    cmds = standin.install()
    import cashel_maya

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 24
CONTENT = "sha256:" + "a" * 64


# Scenes ----------------------------------------------------------------------

def node(name, parent=None, t=(0, 0, 0), r=(0, 0, 0, 1), s=(1, 1, 1), mesh=None, skin=None):
    return {"name": name, "parent": parent, "t": tuple(float(c) for c in t), "r": tuple(float(c) for c in r),
            "s": tuple(float(c) for c in s), "mesh": mesh, "skin": skin}


def material(name="paint", color=(0.75, 0.25, 0.125, 1.0), maps=None):
    return {"name": name, "color": color, "metal": 0.0, "rough": 0.5, "emissive": (0.0, 0.0, 0.0),
            "alpha_mode": "OPAQUE", "alpha_cutoff": 0.5, "double_sided": False, "normal_scale": 1.0,
            "occlusion_strength": 1.0, "maps": maps or {}}


def empty():
    return {"nodes": [], "meshes": [], "materials": [], "images": [], "skins": [], "animations": []}


def cube(half=0.5, offset=(0.0, 0.0, 0.0), material_index=None):
    """A cube with a hard edge at every side: 24 GLB vertices for its 8 corners."""
    positions, normals, uvs, indices = [], [], [], []
    for axis in range(3):
        for sign in (1, -1):
            u, v = ((1, 2), (2, 0), (0, 1))[axis]
            base = len(positions)
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                p = [0.0, 0.0, 0.0]
                p[axis], p[u], p[v] = sign * half, a * half, b * half
                positions.append(tuple(p[i] + offset[i] for i in range(3)))
                n = [0.0, 0.0, 0.0]
                n[axis] = float(sign)
                normals.append(tuple(n))
                uvs.append(((a + 1) / 2, (b + 1) / 2))
            quad = [base, base + 1, base + 2, base, base + 2, base + 3]
            if sign < 0:
                quad = [base, base + 2, base + 1, base, base + 3, base + 2]
            indices += quad
    prim = {"positions": positions, "normals": normals, "uvs": uvs, "indices": indices}
    if material_index is not None:
        prim["material"] = material_index
    return prim


def box_scene():
    scene = empty()
    scene["materials"].append(material())
    scene["meshes"].append({"name": "BoxMesh", "primitives": [cube(material_index=0)]})
    scene["nodes"].append(node("Box", t=(0.25, 0.5, -1.0), r=(0.0, 0.3826834323650898, 0.0, 0.9238795325112867),
                               mesh=0))
    return reread(scene)


def reread(scene):
    """The scene as the reader gives it back, so tests compare like with like."""
    with tempfile.TemporaryDirectory() as scratch:
        path = os.path.join(scratch, "m.glb")
        with open(path, "wb") as file:
            file.write(glb.write(scene))
        return glb.read(path)


# A humanoid's bones by role: parent role and offset from it, in metres.
FINGERS = ("thumb", "index", "middle", "ring", "little")
TRUNK = [("root", None, (0, 0, 0)), ("hips", "root", (0, 1.0, 0)), ("spine", "hips", (0, 0.125, 0)),
         ("chest", "spine", (0, 0.125, 0)), ("upperChest", "chest", (0, 0.125, 0)),
         ("neck", "upperChest", (0, 0.125, 0)), ("head", "neck", (0, 0.125, 0)), ("headEnd", "head", (0, 0.25, 0))]


def side_roles(side):
    s = 1 if side == "left" else -1
    out = [("shoulder", "upperChest", (0.0625 * s, 0.0625, 0)), ("upperArm", "shoulder", (0.125 * s, 0, 0)),
           ("upperArmTwist", "upperArm", (0.125 * s, 0, 0)), ("lowerArm", "upperArm", (0.25 * s, 0, 0)),
           ("lowerArmTwist", "lowerArm", (0.125 * s, 0, 0)), ("hand", "lowerArm", (0.25 * s, 0, 0))]
    for f, finger in enumerate(FINGERS):
        parent = "hand"
        for n in range(1, 5):
            offset = (0.03125 * s, 0, 0.03125 * (f - 2)) if n == 1 else (0.03125 * s, 0, 0)
            out.append((f"{finger}{n}", parent, offset))
            parent = f"{finger}{n}"
    out += [("upperLeg", "hips", (0.125 * s, -0.0625, 0)), ("upperLegTwist", "upperLeg", (0, -0.25, 0)),
            ("lowerLeg", "upperLeg", (0, -0.5, 0)), ("foot", "lowerLeg", (0, -0.375, 0)),
            ("toes", "foot", (0, -0.0625, 0.125)), ("toeEnd", "toes", (0, 0, 0.0625))]
    return [(f"{side}.{role}", f"{side}.{parent}" if parent not in {r for r, _, _ in TRUNK} else parent, offset)
            for role, parent, offset in out]


ROLES = TRUNK + side_roles("left") + side_roles("right")
STANDARD_OF = {"hips": "hips", "spine": "spine", "chest": "chest", "upperChest": "upperChest", "neck": "neck",
               "head": "head"}
for _side in ("left", "right"):
    for _role, _part in (("shoulder", "Shoulder"), ("upperArm", "UpperArm"), ("lowerArm", "LowerArm"),
                         ("hand", "Hand"), ("upperLeg", "UpperLeg"), ("lowerLeg", "LowerLeg"), ("foot", "Foot"),
                         ("toes", "Toes"), ("thumb1", "ThumbMetacarpal"), ("thumb2", "ThumbProximal"),
                         ("thumb3", "ThumbDistal")):
        STANDARD_OF[f"{_side}.{_role}"] = _side + _part
    for _finger in FINGERS[1:]:
        for _n, _part in ((1, "Proximal"), (2, "Intermediate"), (3, "Distal")):
            STANDARD_OF[f"{_side}.{_finger}{_n}"] = f"{_side}{_finger.title()}{_part}"


def mixamo(role):
    side, _, part = role.rpartition(".")
    word = side.title()
    trunk = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "upperChest": "Spine2", "neck": "Neck",
             "head": "Head", "headEnd": "HeadTop_End"}
    if not side:
        return "mixamorig:" + trunk[part] if part in trunk else None
    limbs = {"shoulder": "Shoulder", "upperArm": "Arm", "lowerArm": "ForeArm", "hand": "Hand", "upperLeg": "UpLeg",
             "lowerLeg": "Leg", "foot": "Foot", "toes": "ToeBase", "toeEnd": "Toe_End"}
    if part in limbs:
        return f"mixamorig:{word}{limbs[part]}"
    found = re.fullmatch(r"([a-z]+)(\d)", part)
    if found and found.group(1) in FINGERS:
        name = {"little": "Pinky"}.get(found.group(1), found.group(1).title())
        return f"mixamorig:{word}Hand{name}{found.group(2)}"
    return None


def unreal(role):
    side, _, part = role.rpartition(".")
    s = side[:1]
    trunk = {"root": "root", "hips": "pelvis", "spine": "spine_01", "chest": "spine_02", "upperChest": "spine_03",
             "neck": "neck_01", "head": "head"}
    if not side:
        return trunk.get(part)
    limbs = {"shoulder": "clavicle", "upperArm": "upperarm", "upperArmTwist": "upperarm_twist_01",
             "lowerArm": "lowerarm", "lowerArmTwist": "lowerarm_twist_01", "hand": "hand", "upperLeg": "thigh",
             "upperLegTwist": "thigh_twist_01", "lowerLeg": "calf", "foot": "foot", "toes": "ball"}
    if part in limbs:
        return f"{limbs[part]}_{s}"
    found = re.fullmatch(r"([a-z]+)(\d)", part)
    if found and found.group(1) in FINGERS and found.group(2) != "4":
        name = {"little": "pinky"}.get(found.group(1), found.group(1))
        return f"{name}_0{found.group(2)}_{s}"
    return None


def character_creator(role):
    side, _, part = role.rpartition(".")
    s = side[:1].upper()
    trunk = {"root": "CC_Base_BoneRoot", "hips": "CC_Base_Hip", "spine": "CC_Base_Waist", "chest": "CC_Base_Spine01",
             "upperChest": "CC_Base_Spine02", "neck": "CC_Base_NeckTwist01", "head": "CC_Base_Head"}
    if not side:
        return trunk.get(part)
    limbs = {"shoulder": "Clavicle", "upperArm": "Upperarm", "upperArmTwist": "UpperarmTwist01",
             "lowerArm": "Forearm", "lowerArmTwist": "ForearmTwist01", "hand": "Hand", "upperLeg": "Thigh",
             "lowerLeg": "Calf", "foot": "Foot", "toes": "ToeBase"}
    if part in limbs:
        return f"CC_Base_{s}_{limbs[part]}"
    found = re.fullmatch(r"([a-z]+)(\d)", part)
    if found and found.group(1) in FINGERS and found.group(2) != "4":
        name = {"little": "Pinky", "middle": "Mid"}.get(found.group(1), found.group(1).title())
        return f"CC_Base_{s}_{name}{found.group(2)}"
    return None


def vroid(role):
    side, _, part = role.rpartition(".")
    s = side[:1].upper()
    trunk = {"hips": "Hips", "spine": "Spine", "chest": "Chest", "upperChest": "UpperChest", "neck": "Neck",
             "head": "Head"}
    if not side:
        return "J_Bip_C_" + trunk[part] if part in trunk else None
    limbs = {"shoulder": "Shoulder", "upperArm": "UpperArm", "lowerArm": "LowerArm", "hand": "Hand",
             "upperLeg": "UpperLeg", "lowerLeg": "LowerLeg", "foot": "Foot", "toes": "ToeBase"}
    if part in limbs:
        return f"J_Bip_{s}_{limbs[part]}"
    found = re.fullmatch(r"([a-z]+)(\d)", part)
    if found and found.group(1) in FINGERS and found.group(2) != "4":
        return f"J_Bip_{s}_{found.group(1).title()}{found.group(2)}"
    return None


def plain_words(role):
    """Bone names that never say which side they are on."""
    side, _, part = role.rpartition(".")
    names = {"hips": "pelvis", "spine": "spine", "chest": "spine2", "upperChest": "spine3", "neck": "neck",
             "head": "head", "shoulder": "collar", "upperArm": "upperarm", "lowerArm": "forearm", "hand": "hand",
             "upperLeg": "thigh", "lowerLeg": "shin", "foot": "foot", "toes": "toe"}
    return names.get(part)


STYLES = {"mixamo": mixamo, "unreal": unreal, "cc": character_creator, "vroid": vroid, "plain": plain_words}


def character(style, animate=True, ends_move=False):
    """A skinned humanoid named in style, with a triangle on each bone it moves."""
    named = STYLES[style]
    parent_of = {role: parent for role, parent, _ in ROLES}
    offset_of = {role: offset for role, _, offset in ROLES}
    scene = empty()
    index, world, roles = {}, {}, {}
    for role, parent, offset in ROLES:
        name = named(role)
        if name is None:
            continue
        extra = list(offset)
        p = parent
        while p is not None and p not in index:
            extra = [a + b for a, b in zip(extra, offset_of[p])]
            p = parent_of[p]
        here = tuple(a + b for a, b in zip(extra, world[p] if p is not None else (0, 0, 0)))
        index[role] = len(scene["nodes"])
        world[role] = here
        roles[index[role]] = role
        scene["nodes"].append(node(name, index.get(p), t=extra))
    bones_list = list(range(len(scene["nodes"])))
    ibms = []
    for b in bones_list:
        x, y, z = world[roles[b]]
        ibms.append(maths.compose((-x, -y, -z), (0, 0, 0, 1), (1, 1, 1)))
    scene["skins"].append({"name": "Body_skin", "joints": bones_list, "ibms": ibms})
    prim = {"positions": [], "normals": [], "indices": [], "joints": [], "weights": []}
    for j, b in enumerate(bones_list):
        role = roles[b]
        if not ends_move and (role.endswith("End") or role.endswith("4")):
            continue
        x, y, z = world[role]
        start = len(prim["positions"])
        for dx, dy in ((0.0, 0.0), (0.015625, 0.0), (0.0, 0.015625)):
            prim["positions"].append((x + dx, y + dy, z + 0.0078125))
            prim["normals"].append((0.0, 0.0, 1.0))
            prim["joints"].append((j, 0, 0, 0))
            prim["weights"].append((1.0, 0.0, 0.0, 0.0))
        prim["indices"] += [start, start + 1, start + 2]
    scene["meshes"].append({"name": "BodyMesh", "primitives": [prim]})
    scene["nodes"].append(node("Body", None, mesh=0, skin=0))
    if animate:
        arm = index["left.lowerArm"]
        turn = (0.0, 0.0, math.sin(math.radians(22.5)), math.cos(math.radians(22.5)))
        scene["animations"].append({"name": "wave", "channels": [
            {"node": arm, "path": "rotation", "times": [0.0, 0.5, 1.0],
             "values": [(0.0, 0.0, 0.0, 1.0), turn, (0.0, 0.0, 0.0, 1.0)], "step": False},
            {"node": index["hips"], "path": "translation", "times": [0.0, 0.5],
             "values": [world["hips"], (0.0, 1.0625, 0.0)], "step": True}]})
    # The reader lists nodes parents first, from each root down: use its order.
    nodes = scene["nodes"]
    order, stack = [], [n for n in reversed(range(len(nodes))) if nodes[n]["parent"] is None]
    while stack:
        n = stack.pop()
        order.append(n)
        stack.extend(c for c in reversed(range(len(nodes))) if nodes[c]["parent"] == n)
    place = {n: i for i, n in enumerate(order)}
    return reread(scene), {role: place[i] for role, i in index.items()}


def expected_names(scene, index):
    return {index[role]: STANDARD_OF[role] for role in index if role in STANDARD_OF}


# Job folders -----------------------------------------------------------------

class Studio:
    """A Studio root with one job folder, as the bridge kit lays them out."""

    def __init__(self, test, scene, tool, arguments=None, content=CONTENT, asset="hero", game="mygame"):
        self.scratch = tempfile.mkdtemp()
        test.addCleanup(shutil.rmtree, self.scratch, True)
        self.root = os.path.realpath(self.scratch)
        self.work = os.path.join(self.root, "work", job.PLUGIN, game)
        os.makedirs(self.work)
        self.asset, self.game = asset, game
        self.new_job(scene, tool, arguments, content)

    def new_job(self, scene, tool, arguments=None, content=CONTENT):
        self.hex = "%024x" % random.getrandbits(96)
        self.folder = os.path.join(self.root, "jobs", self.hex)
        os.makedirs(os.path.join(self.folder, "out"))
        os.makedirs(os.path.join(self.folder, "back"))
        with open(os.path.join(self.folder, "out", self.asset + ".glb"), "wb") as file:
            file.write(scene if isinstance(scene, bytes) else glb.write(scene))
        entry = {"link": f"{self.game}/{self.asset}", "asset": self.asset, "name": "Hero", "kind": "model",
                 "file": f"out/{self.asset}.glb", "back": f"back/{self.asset}.glb"}
        if content is not None:
            entry["content"] = content
        self.job = {"layout": 1, "job": self.hex, "plugin": job.PLUGIN, "tool": tool, "game": self.game,
                    "way": "open" if tool == job.EDIT else "job", "arguments": arguments or {},
                    "objects": [entry], "work": self.work}
        self.write_job()
        return self.folder

    def write_job(self):
        with open(os.path.join(self.folder, "job.json"), "w") as file:
            json.dump(self.job, file)

    @property
    def back(self):
        return os.path.join(self.folder, "back", self.asset + ".glb")

    def returned(self):
        return glb.read(self.back) if os.path.exists(self.back) else None

    def linked_box(self):
        return cashel_maya.tree(cashel_maya.find_root(self.job["objects"][0]))[0]

    def said(self):
        with open(os.path.join(self.folder, "said.json")) as file:
            return json.load(file)

    def run(self, script):
        """Run a hidden job script as mayapy would, and give back said.json."""
        standin.reset()
        argv, env = sys.argv, os.environ.get("CASHEL_BRIDGE_JOB")
        sys.argv = [str(SCRIPTS / script), self.folder]
        os.environ["CASHEL_BRIDGE_JOB"] = self.folder
        try:
            runpy.run_path(str(SCRIPTS / script), run_name="__main__")
        finally:
            sys.argv = argv
            if env is None:
                os.environ.pop("CASHEL_BRIDGE_JOB", None)
            else:
                os.environ["CASHEL_BRIDGE_JOB"] = env
        self.assertFalse(standin.state().initialized, "mayapy must be shut down")
        return self.said()

    def open(self):
        """Start Maya's window with edit.py, as the open way does."""
        standin.reset()
        env = os.environ.get("CASHEL_BRIDGE_JOB")
        os.environ["CASHEL_BRIDGE_JOB"] = self.folder
        try:
            runpy.run_path(str(SCRIPTS / "edit.py"), run_name="__main__")
            started = standin.state().deferred.pop()
            started()
        finally:
            if env is None:
                os.environ.pop("CASHEL_BRIDGE_JOB", None)
            else:
                os.environ["CASHEL_BRIDGE_JOB"] = env
        return standin.state().messages

    def assertFalse(self, value, message):
        if value:
            raise AssertionError(message)

    def note(self, content):
        with open(os.path.join(self.work, self.asset + ".studio.json"), "w") as file:
            json.dump({"content": content}, file)


def triangles_of(scene, digits=4):
    """Every triangle as a sorted tuple of rounded world-free corner positions."""
    out = []
    for mesh in scene["meshes"]:
        for prim in mesh["primitives"]:
            p, ind = prim["positions"], prim["indices"]
            for k in range(0, len(ind), 3):
                out.append(tuple(sorted(tuple(round(c, digits) + 0.0 for c in p[i]) for i in ind[k:k + 3])))
    return sorted(out)


# Tests -------------------------------------------------------------------------

class Maths(unittest.TestCase):
    def test_euler_turns_match_mayas_rotate_order(self):
        rng = random.Random(7)
        for _ in range(200):
            angles = [rng.uniform(-180, 180) for _ in range(3)]
            t = [rng.uniform(-5, 5) for _ in range(3)]
            s = [rng.uniform(0.5, 2) for _ in range(3)]
            ours = maths.compose(t, maths.quaternion_from_euler(angles), s)
            # The stand-in builds Maya's matrix from three rotation matrices.
            self.assertTrue(maths.close(ours, standin.matrix_of(t, angles, s), 1e-9))
            back = maths.quaternion_from_euler(maths.euler_of(maths.quaternion_from_euler(angles)))
            self.assertTrue(maths.same_turn(back, maths.quaternion_from_euler(angles), 1e-12))

    def test_decompose_inverse_and_multiply(self):
        rng = random.Random(3)
        for _ in range(100):
            q = maths.normalised([rng.uniform(-1, 1) for _ in range(4)])
            t, s = [rng.uniform(-3, 3) for _ in range(3)], [rng.uniform(0.2, 3) for _ in range(3)]
            m = maths.compose(t, q, s)
            t2, q2, s2 = maths.decompose(m)
            self.assertTrue(maths.close(t2, t, 1e-9) and maths.close(s2, s, 1e-9))
            self.assertTrue(maths.same_turn(q2, q, 1e-12))
            self.assertTrue(maths.close(maths.multiply(m, maths.inverse(m)), maths.IDENTITY, 1e-9))
        self.assertIsNone(maths.inverse(maths.compose((0, 0, 0), (0, 0, 0, 1), (1, 0, 1))))
        # a then b: move along x, then turn a quarter about z, lands on y.
        a = maths.compose((1, 0, 0), (0, 0, 0, 1), (1, 1, 1))
        b = maths.compose((0, 0, 0), (0, 0, math.sqrt(0.5), math.sqrt(0.5)), (1, 1, 1))
        self.assertTrue(maths.close(maths.multiply(a, b)[12:15], (0, 1, 0), 1e-12))

    def test_nearest_euler_avoids_long_spins(self):
        self.assertTrue(maths.close(maths.nearest_euler((0, 0, -179), (0, 0, 179)), (0, 0, 181), 1e-9))
        flipped = maths.nearest_euler((180, 0, 180), (0, 179, 0))
        self.assertTrue(maths.same_turn(maths.quaternion_from_euler(flipped),
                                        maths.quaternion_from_euler((180, 0, 180)), 1e-12))
        self.assertTrue(maths.close(flipped, (0, 180, 0), 1e-9) or maths.close(flipped, (360, 180, 360), 1e-9))

    def test_thin_keeps_ends_and_corners(self):
        times = [i / 10 for i in range(11)]
        values = [(t, 0.0, 0.0) if t <= 0.5 else (0.5, 0.0, 0.0) for t in times]
        kept_t, kept_v = maths.thin(times, values, False)
        self.assertEqual(kept_t, [0.0, 0.5, 1.0])
        self.assertEqual(kept_v[1], (0.5, 0.0, 0.0))
        quarter = [maths.normalised((0, 0, math.sin(a / 2), math.cos(a / 2))) for a in
                   [i * math.pi / 20 for i in range(11)]]
        self.assertEqual(maths.thin(times, quarter, True)[0], [0.0, 1.0])


class Glb(unittest.TestCase):
    def full_scene(self):
        scene, index = character("mixamo")
        scene["images"].append({"name": "skin", "mime": "image/png", "data": PNG})
        scene["materials"].append(material("skin", maps={"base": {"image": 0, "sampler": {"magFilter": 9728}}}))
        scene["meshes"][0]["primitives"][0]["material"] = 0
        prim = scene["meshes"][0]["primitives"][0]
        prim["uvs"] = [(0.25, 0.75)] * len(prim["positions"])
        prim["colors"] = [(1.0, 0.5, 0.0, 1.0)] * len(prim["positions"])
        scene["nodes"][0]["extras"] = {"socket": "hat"}
        return scene, index

    def test_round_trip_keeps_everything(self):
        scene, _ = self.full_scene()
        first = reread(scene)
        again = reread(first)
        self.assertEqual(glb.write(first), glb.write(again), "the writer must be deterministic")
        self.assertEqual([n["name"] for n in first["nodes"]], [n["name"] for n in scene["nodes"]])
        self.assertEqual(first["nodes"][0]["extras"], {"socket": "hat"})
        self.assertEqual(first["images"][0]["data"], PNG)
        self.assertEqual(first["materials"][0]["maps"]["base"]["sampler"], {"magFilter": 9728})
        animation = first["animations"][0]
        self.assertEqual(animation["name"], "wave")
        self.assertEqual([c["step"] for c in animation["channels"]], [False, True])
        self.assertEqual(triangles_of(first), triangles_of(scene))
        self.assertEqual(glb.triangles(first), glb.triangles(scene))

    def edited(self, scene, change):
        data = glb.write(scene)
        length = struct.unpack_from("<I", data, 12)[0]
        document = json.loads(data[20:20 + length])
        rest = data[20 + length:]
        change(document)
        text = json.dumps(document).encode()
        text += b" " * (-len(text) % 4)
        body = struct.pack("<II", len(text), 0x4E4F534A) + text + rest
        return struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body

    def refused(self, data, words):
        with tempfile.TemporaryDirectory() as scratch:
            path = os.path.join(scratch, "x.glb")
            with open(path, "wb") as file:
                file.write(data)
            with self.assertRaises(job.Problem) as caught:
                glb.read(path)
        self.assertIn(words, str(caught.exception))
        self.assertNotIn(scratch, str(caught.exception))

    def test_refusals_are_plain(self):
        scene = box_scene()
        self.refused(self.edited(scene, lambda d: d.update(extensionsRequired=["KHR_draco_mesh_compression"])),
                     "KHR_draco_mesh_compression")
        self.refused(self.edited(scene, lambda d: d["meshes"][0]["primitives"][0].update(mode=1)), "points or lines")
        self.refused(self.edited(scene, lambda d: d["meshes"][0]["primitives"][0].update(
            targets=[{"POSITION": 0}])), "blend shapes")
        self.refused(self.edited(scene, lambda d: d["materials"][0].update(
            occlusionTexture={"index": 0, "texCoord": 1})), "second set of texture positions")
        long, _ = character("mixamo")
        long["animations"][0]["channels"][0]["times"][-1] = 3601.0
        self.refused(glb.write(long), "more than an hour of animation")
        self.refused(glb.write(scene)[:40], "damaged")
        self.refused(self.edited(scene, lambda d: d["nodes"][0].update(children=[0])), "damaged")

    def test_more_than_four_weights_keep_the_strongest(self):
        joints, weights = glb.strongest([[(0, 1, 2, 3)], [(4, 5, 0, 0)]],
                                        [[(0.1, 0.2, 0.05, 0.3)], [(0.25, 0.1, 0.0, 0.0)]], 1)
        self.assertEqual(sorted(joints[0]), [0, 1, 3, 4])
        self.assertAlmostEqual(sum(weights[0]), 1.0)


class Jobs(unittest.TestCase):
    def test_a_good_job_reads(self):
        studio = Studio(self, box_scene(), "clean_up_model")
        os.environ["CASHEL_BRIDGE_JOB"] = studio.folder
        self.addCleanup(os.environ.pop, "CASHEL_BRIDGE_JOB", None)
        folder = job.job_folder(studio.folder)
        self.assertEqual(job.read_job(folder, "clean_up_model")["work"], studio.work)

    def test_bad_jobs_are_refused(self):
        studio = Studio(self, box_scene(), "clean_up_model")
        good = json.loads(json.dumps(studio.job))
        cases = [
            lambda j: j.update(tool="rename_bones"),
            lambda j: j.update(plugin="cashel.gimp-bridge"),
            lambda j: j.update(way="open"),
            lambda j: j.update(game="../other"),
            lambda j: j.update(work="/tmp"),
            lambda j: j["objects"][0].update(asset="../hero", file="out/../hero.glb"),
            lambda j: j["objects"][0].update(asset="con", link="mygame/con", file="out/con.glb", back="back/con.glb"),
            lambda j: j["objects"][0].update(file="out/hero.vox"),
            lambda j: j["objects"][0].update(kind="sound"),
            lambda j: j["objects"].append(dict(j["objects"][0])),
            lambda j: j.update(layout=True),
        ]
        for change in cases:
            studio.job = json.loads(json.dumps(good))
            change(studio.job)
            studio.write_job()
            with self.subTest(job=studio.job), self.assertRaises(job.Problem):
                job.read_job(studio.folder, "clean_up_model")

    def test_job_folder_must_be_the_named_one(self):
        studio = Studio(self, box_scene(), "clean_up_model")
        other = os.path.join(studio.root, "jobs", "b" * 24)
        os.makedirs(other)
        os.environ["CASHEL_BRIDGE_JOB"] = studio.folder
        self.addCleanup(os.environ.pop, "CASHEL_BRIDGE_JOB", None)
        with self.assertRaises(job.Problem):
            job.job_folder(other)
        bad = os.path.join(studio.root, "jobs", "not-a-job")
        os.makedirs(bad)
        os.environ["CASHEL_BRIDGE_JOB"] = bad
        with self.assertRaises(job.Problem):
            job.job_folder()

    def test_unknown_settings_and_numbers(self):
        with self.assertRaisesRegex(job.Problem, "no setting called sharpen"):
            job.known({"sharpen": 1, "asset": "x"}, ("weld",))
        job.known({"asset": "x", "weld": 0.1}, ("weld",))
        for bad in (True, "1", float("nan"), 0.5):
            with self.assertRaises(job.Problem):
                job.number({"weld": bad}, "weld", 0.0001, 0, 0.1)
        self.assertEqual(job.number({}, "weld", 0.0001, 0, 0.1), 0.0001)
        with self.assertRaises(job.Problem):
            job.new_enough(20230000)


class Bones(unittest.TestCase):
    def test_common_rigs_match(self):
        for style in ("mixamo", "unreal", "cc", "vroid"):
            with self.subTest(style=style):
                scene, index = character(style, animate=False)
                scene = reread(scene)
                found = bones.match(scene)
                self.assertEqual(found, expected_names(scene, index))

    def test_end_bones_that_move_nothing_are_ends(self):
        # With every Mixamo tip skinned, the number still says it is an end.
        scene, index = character("mixamo", animate=False, ends_move=True)
        self.assertEqual(bones.match(scene), expected_names(scene, index))
        # Unreal has no tip bones: the last finger bone is the distal one even if unused.
        scene, index = character("unreal", animate=False)
        self.assertEqual(bones.match(scene, used=set()), expected_names(scene, index))

    def test_side_from_position_when_names_dont_say(self):
        scene, index = character("plain", animate=False)
        found = bones.match(scene)
        for role in ("left.hand", "right.hand", "left.upperLeg", "right.foot", "left.upperArm"):
            self.assertEqual(found[index[role]], STANDARD_OF[role])

    def test_words(self):
        self.assertEqual(bones.words("mixamorig:RightHand")["side"], "right")
        self.assertEqual(bones.words("mixamorig:RightHand")["text"], "hand")
        self.assertEqual(bones.words("Back")["text"], "back")
        self.assertEqual(bones.words("J_Bip_L_UpperArm")["side"], "left")
        self.assertEqual(bones.words("Bip01_L_Forearm")["text"], "forearm")

    def test_problems_name_what_is_missing(self):
        scene, index = character("mixamo", animate=False)
        scene["nodes"][index["right.hand"]]["name"] = "mixamorig:RightPaw"
        with self.assertRaisesRegex(job.Problem, "a right hand"):
            bones.match(scene)
        no_bones = box_scene()
        with self.assertRaisesRegex(job.Problem, "no skeleton"):
            bones.match(no_bones)

    def test_given_names(self):
        scene, index = character("mixamo", animate=False)
        self.assertEqual(bones.given(scene, {"mixamorig:Hips": "hips"}), {index["hips"]: "hips"})
        for names, words in (({"mixamorig:Hips": "pelvis"}, "isn't one of Cashel's"),
                             ({"nope": "hips"}, "no bone called"),
                             ({"mixamorig:Hips": "hips", "mixamorig:Spine": "hips"}, "one bone only"),
                             ([], "Give names"), ({}, "Give names")):
            with self.assertRaisesRegex(job.Problem, words):
                bones.given(scene, names)

    def test_rename_moves_clashing_names_aside(self):
        scene, index = character("mixamo", animate=False)
        scene["nodes"][-1]["name"] = "hips"
        changed = bones.rename(scene, {index["hips"]: "hips"})
        self.assertEqual(changed, 1)
        self.assertEqual(scene["nodes"][-1]["name"], "hips_old")


class MayaScene(unittest.TestCase):
    def setUp(self):
        standin.reset()
        self.scratch = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.entry = {"link": "g/hero", "asset": "hero", "name": "Hero", "content": CONTENT}

    def build(self, scene):
        return cashel_maya.build(reread(scene), self.entry, self.scratch)

    def test_box_round_trip(self):
        scene = box_scene()
        root = self.build(scene)
        shapes = cmds.ls(type="mesh")
        self.assertEqual(len(shapes), 1)
        # Hard edges are kept per corner, so the 24 GLB points are 8 in Maya.
        self.assertEqual(cmds.polyEvaluate(shapes[0], vertex=True), 8)
        self.assertEqual(cmds.getAttr(shapes[0] + ".cashel_name"), "BoxMesh")
        # Maya works in centimetres.
        box = cmds.ls(type="transform", long=True)[1]
        self.assertTrue(maths.close(cmds.getAttr(box + ".translate")[0], (25.0, 50.0, -100.0), 1e-9))
        back = cashel_maya.read(cashel_maya.find_root(self.entry))
        self.assertEqual(triangles_of(back), triangles_of(scene))
        self.assertTrue(maths.close(back["nodes"][0]["t"], scene["nodes"][0]["t"], 1e-9))
        self.assertTrue(maths.same_turn(back["nodes"][0]["r"], scene["nodes"][0]["r"], 1e-12))
        self.assertEqual(back["materials"][0]["color"], scene["materials"][0]["color"])
        prim = back["meshes"][0]["primitives"][0]
        self.assertEqual(len(prim["positions"]), 24, "corners split again where normals differ")
        self.assertEqual(glb.write(back), glb.write(reread(back)))
        self.assertEqual(cashel_maya.find_root(self.entry), root)

    def test_character_round_trip(self):
        scene, index = character("mixamo")
        scene = reread(scene)
        root = self.build(scene)
        self.assertEqual(cmds.currentUnit(query=True, time=True), "ntsc")
        body = [n for n in cashel_maya.tree(root) if n.endswith("|Body")][0]
        self.assertFalse(cmds.getAttr(body + ".inheritsTransform"), "a skinned mesh follows its bones only")
        back = cashel_maya.read(root)
        self.assertEqual([n["name"] for n in back["nodes"]], [n["name"] for n in scene["nodes"]])
        for ours, theirs in zip(back["nodes"], scene["nodes"]):
            self.assertTrue(maths.close(ours["t"], theirs["t"], 1e-9), (ours, theirs))
        self.assertEqual(triangles_of(back), triangles_of(scene))
        skin = back["skins"][0]
        self.assertEqual(skin["joints"], scene["skins"][0]["joints"])
        for a, b in zip(skin["ibms"], scene["skins"][0]["ibms"]):
            self.assertTrue(maths.close(a, b, 1e-6))
        prim = back["meshes"][0]["primitives"][0]
        by_position = {tuple(round(c, 4) for c in p): j[0] for p, j in zip(prim["positions"], prim["joints"])}
        source = scene["meshes"][0]["primitives"][0]
        for p, j in zip(source["positions"], source["joints"]):
            self.assertEqual(by_position[tuple(round(c, 4) for c in p)], j[0])
        animation = back["animations"][0]
        self.assertEqual(animation["name"], "wave")
        rotation = next(c for c in animation["channels"] if c["path"] == "rotation")
        self.assertEqual(rotation["node"], index["left.lowerArm"])
        self.assertEqual(rotation["times"], [0.0, 0.5, 1.0])
        self.assertTrue(maths.same_turn(rotation["values"][1], scene["animations"][0]["channels"][0]["values"][1],
                                        1e-9))
        move = next(c for c in animation["channels"] if c["path"] == "translation")
        self.assertTrue(move["step"])
        self.assertEqual(move["times"], [0.0, 0.5])
        # The clip is a bookmark on Maya's time slider, after the rest pose.
        marks = cmds.ls(type="timeSliderBookmark")
        self.assertEqual([cmds.getAttr(m + ".name") for m in marks], ["wave"])
        self.assertEqual((cmds.getAttr(marks[0] + ".timeRangeStart"), cmds.getAttr(marks[0] + ".timeRangeStop")),
                         (10, 40))

    def test_clips_without_bookmarks_use_the_note(self):
        standin.state().can_bookmark = False
        scene, _ = character("unreal")
        root = self.build(scene)
        self.assertEqual(cmds.ls(type="timeSliderBookmark"), [])
        self.assertEqual(cashel_maya.clips_of(root), [{"name": "wave", "start": 10, "end": 40}])
        self.assertEqual(cashel_maya.read(root)["animations"][0]["name"], "wave")

    def test_bound_pose_is_read_whatever_the_frame(self):
        scene, index = character("vroid")
        root = self.build(scene)
        cmds.currentTime(25)
        back = cashel_maya.read(root)
        self.assertEqual(triangles_of(back), triangles_of(reread(scene)))

    def test_a_posed_skin_is_undone_point_by_point(self):
        scene, index = character("mixamo")
        root = self.build(scene)
        arm = next(j for j in cmds.ls(type="joint", long=True) if j.endswith("LeftArm"))
        cmds.setAttr(arm + ".rotateX", 40.0)
        shape = standin.MFnMesh(types.SimpleNamespace(node=standin.find(cmds.ls(type="mesh")[0])))
        posed = [(p.x, p.y, p.z) for p in shape.getPoints(None)]
        self.assertNotEqual(sorted(round(c, 4) for p in posed for c in p),
                            sorted(round(c * 100, 4) for t in triangles_of(reread(scene)) for p in t for c in p))
        back = cashel_maya.read(root)
        self.assertEqual(triangles_of(back), triangles_of(reread(scene)))
        for normal in back["meshes"][0]["primitives"][0]["normals"]:
            self.assertTrue(maths.close(normal, (0.0, 0.0, 1.0), 1e-6), normal)

    def test_a_skin_bound_away_from_the_origin_comes_back_where_it_was(self):
        scene, _ = character("vroid")
        root = self.build(scene)
        cluster = standin.find(cmds.ls(type="skinCluster")[0])
        shape = standin.find(cmds.ls(type="mesh")[0])
        # As if the mesh had been bound while its object stood 2 m to the side.
        moved = maths.compose((200.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0), (1.0, 1.0, 1.0))
        cluster.skin["geometry"] = moved
        shape.mesh["points"] = [(x - 200.0, y, z) for x, y, z in shape.mesh["points"]]
        self.assertEqual(triangles_of(cashel_maya.read(root)), triangles_of(reread(scene)))

    def test_what_hangs_under_a_skinned_mesh_keeps_its_place(self):
        scene, _ = character("vroid")
        root = self.build(scene)
        body = next(n for n in cmds.ls(type="transform", long=True) if n.endswith("|Body"))
        cmds.setAttr(body + ".translate", 100.0, 0.0, 0.0, type="double3")
        prop = cmds.createNode("transform", name="Prop", parent=body, skipSelect=True)
        cmds.setAttr(cmds.ls(prop, long=True)[0] + ".translate", 10.0, 0.0, 0.0, type="double3")
        back = cashel_maya.read(root)
        found = next(n for n in back["nodes"] if n["name"] == "Prop")
        self.assertTrue(maths.close(found["t"], (1.1, 0.0, 0.0), 1e-9), found["t"])
        self.assertEqual(back["nodes"][found["parent"]]["t"], (0.0, 0.0, 0.0))

    def test_a_dual_quaternion_skin_is_refused(self):
        root = self.build(character("vroid")[0])
        standin.find(cmds.ls(type="skinCluster")[0]).skin["method"] = 1
        with self.assertRaisesRegex(job.Problem, "Classic Linear"):
            cashel_maya.read(root)

    def test_a_shape_maya_refuses_is_made_unwelded(self):
        standin.state().refuse_weld = 24  # the box welded has 8 points
        root = self.build(box_scene())
        self.assertEqual(cmds.polyEvaluate(cmds.ls(type="mesh")[0], vertex=True), 24)
        self.assertEqual(triangles_of(cashel_maya.read(root)), triangles_of(box_scene()))

    def test_a_copy_of_the_group_exports_nothing(self):
        self.build(box_scene())
        self.build(box_scene())
        with self.assertRaisesRegex(job.Problem, "exactly one linked group"):
            cashel_maya.find_root(self.entry)

    def test_textures_come_back(self):
        scene = box_scene()
        scene["images"].append({"name": "wood", "mime": "image/png", "data": PNG})
        scene["materials"][0]["maps"] = {"base": {"image": 0}, "normal": {"image": 0}}
        scene["materials"][0]["normal_scale"] = 0.5
        root = self.build(scene)
        back = cashel_maya.read(root)
        self.assertEqual(sorted(back["materials"][0]["maps"]), ["base", "normal"])
        self.assertEqual(back["images"][0]["data"], PNG)
        self.assertEqual(back["materials"][0]["normal_scale"], 0.5)

    def test_a_texture_from_elsewhere_is_named_and_one_on_another_computer_refused(self):
        scene = box_scene()
        scene["images"].append({"name": "wood", "mime": "image/png", "data": PNG})
        scene["materials"][0]["maps"] = {"base": {"image": 0}}
        studio = Studio(self, scene, job.EDIT)
        studio.open()
        texture = cmds.ls(type="file")[0]
        with unittest.mock.patch.dict(os.environ, CASHEL_BRIDGE_JOB=studio.folder):
            cmds.setAttr(studio.linked_box() + ".translate", 1.0, 0.0, 0.0, type="double3")
            cmds.file(save=True, type="mayaAscii")
            self.assertEqual(standin.state().messages[-1], "Sent to Studio: 12 triangles.")
            outside = os.path.join(studio.scratch, "holiday.png")
            with open(outside, "wb") as file:
                file.write(PNG)
            cmds.setAttr(texture + ".fileTextureName", outside, type="string")
            cmds.file(save=True, type="mayaAscii")
            self.assertEqual(standin.state().messages[-1],
                             "Sent to Studio: 12 triangles, with holiday.png from outside the model.")
            for path in ("//server/share/wood.png", "\\\\server\\share\\wood.png",
                         "/\\server/share/wood.png", "\\/server/share/wood.png"):
                cmds.setAttr(texture + ".fileTextureName", path, type="string")
                with self.assertRaisesRegex(job.Problem, "on another computer"):
                    cashel_maya.read(cashel_maya.find_root(studio.job["objects"][0]))

    def test_what_the_game_keeps_on_clips_and_materials_comes_back(self):
        scene, _ = character("mixamo")
        scene["animations"][0]["extras"] = {"moments": [{"name": "clap", "at": 0.5}]}
        scene["materials"].append(material("skin"))
        scene["materials"][0]["extras"] = {"wet": True}
        scene["meshes"][0]["primitives"][0]["material"] = 0
        root = self.build(scene)
        back = cashel_maya.read(root)
        self.assertEqual(back["animations"][0]["extras"], {"moments": [{"name": "clap", "at": 0.5}]})
        self.assertEqual(back["materials"][0]["extras"], {"wet": True})
        self.assertEqual(reread(back)["animations"][0]["extras"], back["animations"][0]["extras"])
        # They belong to the clip of that name, not to another.
        mark = cmds.ls(type="timeSliderBookmark")[0]
        cmds.setAttr(mark + ".name", "clap", type="string")
        self.assertNotIn("extras", cashel_maya.read(root)["animations"][0])

    def test_a_look_maya_loses_is_said(self):
        data = Glb.edited(self, box_scene(), lambda d: d.update(extensionsUsed=["KHR_materials_" + "x" * 60]))
        root = cashel_maya.build(glb.read(self.kept(data)), self.entry, self.scratch)
        self.assertEqual(cashel_maya.lost(root), " This model uses KHR_materials_" + "x" * 26 + "..., which the bridge "
                         "can't carry through Maya, so what comes back goes without.")

    def kept(self, data):
        path = os.path.join(self.scratch, "x.glb")
        with open(path, "wb") as file:
            file.write(data)
        return path


class Tools(unittest.TestCase):
    def test_clean_up_welds_prunes_and_tidies(self):
        scene = box_scene()
        gap = 0.00006103515625
        scene["meshes"].append({"name": "Sheet", "primitives": [{
            "positions": [(0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (1.0, 1.0, 0.0), (0.0, 0.0, gap), (1.0, 1.0, gap),
                          (0.0, 1.0, gap), (2.0, 0.0, 0.0), (3.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
            "indices": [0, 1, 2, 3, 4, 5, 6, 7, 8]}]})
        scene["nodes"].append(node("Sheet", mesh=1))
        scene["nodes"].append(node("Socket", t=(0, 2, 0)))
        scene["nodes"] += [node("Empty%d" % n + "x" * 60 * (n == 1)) for n in range(1, 8)]
        studio = Studio(self, scene, "clean_up_model")
        said = studio.run("clean_up.py")
        self.assertEqual(said, {"says": "Maya cleaned up the model: 15 to 14 triangles, 33 to 28 points, "
                                        '8 empty groups removed ("Socket", "Empty1' + "x" * 34 + '...", '
                                        '"Empty2", "Empty3", "Empty4", "Empty5" and 2 more).'})
        back = studio.returned()
        self.assertEqual([n["name"] for n in back["nodes"]], ["Box", "Sheet"])
        self.assertEqual(len(back["meshes"][1]["primitives"][0]["positions"]), 4)

    def test_clean_model_is_left_alone(self):
        studio = Studio(self, box_scene(), "clean_up_model")
        self.assertEqual(studio.run("clean_up.py"), {"says": "Nothing to clean up: the model was left as it was."})
        self.assertIsNone(studio.returned())

    def test_clean_up_keeps_a_point_under_a_bone(self):
        scene, index = character("mixamo", animate=False)
        hand = next(at for at, one in enumerate(scene["nodes"]) if one["name"].endswith("RightHand"))
        scene["nodes"].append(node("Sword point", parent=hand))
        scene["nodes"].append(node("Loose"))
        studio = Studio(self, scene, "clean_up_model", {"prune": 0})
        self.assertIn('1 empty group removed ("Loose")', studio.run("clean_up.py")["says"])
        names = [n["name"] for n in studio.returned()["nodes"]]
        self.assertIn("Sword point", names)
        self.assertNotIn("Loose", names)

    def test_clean_up_prunes_weights(self):
        scene, _ = character("mixamo", animate=False)
        prim = scene["meshes"][0]["primitives"][0]
        prim["joints"][0] = (0, 1, 0, 0)
        prim["weights"][0] = (0.995, 0.005, 0.0, 0.0)
        studio = Studio(self, scene, "clean_up_model", {"weld": 0})
        said = studio.run("clean_up.py")
        self.assertIn("skin weights under 0.01 pruned", said["says"])
        weights = studio.returned()["meshes"][0]["primitives"][0]["weights"]
        self.assertTrue(all(max(w) == 1.0 for w in weights))

    def test_clean_up_settings_are_checked(self):
        studio = Studio(self, box_scene(), "clean_up_model", {"weld": 5})
        self.assertEqual(studio.run("clean_up.py"), {"problem": "Choose a number between 0 and 0.1 for weld."})
        studio = Studio(self, box_scene(), "clean_up_model", {"smooth": 1})
        self.assertEqual(studio.run("clean_up.py"), {"problem": "This tool has no setting called smooth."})
        self.assertIsNone(studio.returned())

    def test_rename_bones(self):
        scene, index = character("mixamo")
        scene["nodes"][-1]["name"] = "hips"
        studio = Studio(self, scene, "rename_bones", {"check": True})
        said = studio.run("rename_bones.py")["says"]
        self.assertTrue(said.startswith("Would rename 52 bones: mixamorig:Hips to hips;"), said)
        self.assertIsNone(studio.returned())
        studio.new_job(scene, "rename_bones")
        said = studio.run("rename_bones.py")["says"]
        self.assertTrue(said.startswith("Renamed 52 bones to Cashel's skeleton, with its 1 clip kept: "), said)
        back = studio.returned()
        names = [n["name"] for n in back["nodes"]]
        for role, standard in STANDARD_OF.items():
            if role in index:
                self.assertEqual(names[index[role]], standard)
        self.assertEqual(names[index["headEnd"]], "mixamorig:HeadTop_End")
        self.assertEqual(names[-1], "hips_old")
        self.assertEqual(back["animations"][0]["name"], "wave")
        self.assertEqual(triangles_of(back), triangles_of(reread(scene)))
        # Done again, there is nothing to do.
        studio.new_job(glb.read(studio.back), "rename_bones")
        self.assertEqual(studio.run("rename_bones.py"), {"says": bones.UNCHANGED})

    def test_rename_bones_with_given_names(self):
        scene, index = character("unreal", animate=False)
        studio = Studio(self, scene, "rename_bones", {"names": {"pelvis": "hips", "head": "head"}})
        self.assertEqual(studio.run("rename_bones.py"), {"says": "Renamed 1 bones to Cashel's skeleton: pelvis to hips."})
        self.assertEqual(studio.returned()["nodes"][index["hips"]]["name"], "hips")
        studio.new_job(scene, "rename_bones", {"names": {"pelvis": "tail"}})
        self.assertIn("isn't one of Cashel's bone names", studio.run("rename_bones.py")["problem"])
        studio.new_job(scene, "rename_bones", {"check": "yes"})
        self.assertEqual(studio.run("rename_bones.py"), {"problem": "Set check to true or false."})

    def test_bake_from_the_glb_at_a_new_rate(self):
        scene, index = character("vroid")
        studio = Studio(self, scene, "bake_animation", {"fps": 24})
        said = studio.run("bake.py")["says"]
        self.assertTrue(said.startswith("Baked 1 clip (wave) from the model in Studio at 24 frames a second: "), said)
        back = studio.returned()
        animation = back["animations"][0]
        moved = {c["node"] for c in animation["channels"]}
        # Only the bones the clip moves come back with keys.
        self.assertEqual(moved, {index["left.lowerArm"], index["hips"]})
        rotation = next(c for c in animation["channels"] if c["path"] == "rotation")
        self.assertAlmostEqual(rotation["times"][-1], 1.0)
        self.assertTrue(all(abs(t * 24 - round(t * 24)) < 1e-4 for t in rotation["times"]))
        self.assertTrue(maths.same_turn(rotation["values"][0], (0, 0, 0, 1), 1e-9))
        self.assertEqual(standin.state().unit, "film")

    def test_bake_from_the_rig_in_the_kept_file(self):
        scene, index = character("mixamo")
        studio = Studio(self, scene, "bake_animation")
        # The person's Maya file: the head is turned by a rig, not by keys.
        standin.reset()
        root = cashel_maya.from_glb(studio.folder, studio.job["objects"][0], os.path.join(studio.scratch, "p"))
        head = [n for n in cashel_maya.tree(root) if n.endswith("mixamorig_Head")][0]
        standin.find(head).drivers["rotateY"] = ("wave", 30.0, 0.25, 0.0)
        cmds.file(rename=job.working_file(studio.work, "hero"))
        cmds.file(save=True, type="mayaAscii")
        studio.note(CONTENT)
        said = studio.run("bake.py")["says"]
        self.assertTrue(said.startswith("Baked 1 clip (wave) from your Maya file's rig at 30 frames a second"), said)
        channels = studio.returned()["animations"][0]["channels"]
        turned = next(c for c in channels if c["node"] == index["head"] and c["path"] == "rotation")
        self.assertEqual(len(turned["times"]), 31, "a rig is baked to a key on every frame")
        angle = math.degrees(2 * math.atan2(turned["values"][5][1], turned["values"][5][3]))
        self.assertAlmostEqual(angle, 30.0 * math.sin(15 * 0.25), places=4)
        bakes = [c[1] for c in standin.state().calls if c[0] == "bakeResults"]
        self.assertEqual(len(bakes), 1, "one bake, so the rig drives every clip")
        self.assertEqual(bakes[0]["time"], (0, 40))

    def test_bake_with_nothing_to_bake(self):
        studio = Studio(self, box_scene(), "bake_animation")
        self.assertEqual(studio.run("bake.py"), {"problem": "There was no animation to bake. Nothing was changed."})
        studio = Studio(self, box_scene(), "bake_animation", {"fps": 12})
        self.assertIn("Choose fps from", studio.run("bake.py")["problem"])

    def test_update_from_maya(self):
        studio = Studio(self, box_scene(), "update_from_maya")
        self.assertIn("There's no Maya file of this model", studio.run("update.py")["problem"])
        standin.reset()
        root = cashel_maya.from_glb(studio.folder, studio.job["objects"][0], os.path.join(studio.scratch, "p"))
        box = cashel_maya.tree(root)[0]
        cmds.setAttr(box + ".translate", 0.0, 300.0, 0.0, type="double3")
        cmds.file(rename=job.working_file(studio.work, "hero"))
        cmds.file(save=True, type="mayaAscii")
        studio.note("sha256:older")
        self.assertIn("There's no Maya file of this model", studio.run("update.py")["problem"])
        studio.note(CONTENT)
        self.assertEqual(studio.run("update.py"), {"says": "Sent the model from your Maya file: 12 triangles."})
        self.assertTrue(maths.close(studio.returned()["nodes"][0]["t"], (0.0, 3.0, 0.0), 1e-9))
        # Once Studio has what was sent, the kept file is still of its model.
        with open(studio.back, "rb") as file:
            taken = file.read()
        entry = studio.job["objects"][0]
        self.assertTrue(job.still_ours(studio.work, entry), "a refused model leaves the kept file as it was")
        self.assertTrue(job.still_ours(studio.work, dict(entry, content="sha256:" + hashlib.sha256(taken).hexdigest())))
        self.assertFalse(job.still_ours(studio.work, dict(entry, content="sha256:" + "b" * 64)))
        self.assertIn(("file", {"open": True, "force": True, "executeScriptNodes": False}),
                      [(c[0], {k: v for k, v in c[1].items()}) for c in standin.state().calls if c[0] == "file"])

    def test_a_crash_says_nothing_private(self):
        studio = Studio(self, b"glTF" + b"\x00" * 40, "clean_up_model")
        said = studio.run("clean_up.py")
        self.assertIn("damaged", said["problem"])
        self.assertNotIn(studio.root, json.dumps(said))
        broken = cashel_maya.read

        def crash(root):
            raise RuntimeError("secret " + studio.root)
        cashel_maya.read = crash
        self.addCleanup(setattr, cashel_maya, "read", broken)
        studio = Studio(self, box_scene(), "clean_up_model")
        said = studio.run("clean_up.py")
        self.assertTrue(said["problem"].startswith("Maya stopped while doing this job"))
        self.assertNotIn("secret", json.dumps(said))

    def test_old_maya_is_refused(self):
        studio = Studio(self, box_scene(), "clean_up_model")
        old = standin.API_VERSION
        standin.API_VERSION = 20230000
        self.addCleanup(setattr, standin, "API_VERSION", old)
        self.assertEqual(studio.run("clean_up.py"), {"problem": job.OLDEST_WORDS})


class EditInMaya(unittest.TestCase):
    def test_open_save_save_as_and_reopen(self):
        studio = Studio(self, box_scene(), job.EDIT)
        messages = studio.open()
        path = job.working_file(studio.work, "hero")
        self.assertTrue(os.path.isfile(path))
        self.assertEqual(job.note_of(studio.work, "hero"), {"content": CONTENT})
        self.assertEqual(messages[-1], "Opened. Save this file to send the linked group back to Studio.")
        self.assertIsNone(studio.returned(), "opening sends nothing back")

        # A save sends the linked group back as the same model.
        box = cashel_maya.tree(cashel_maya.find_root(studio.job["objects"][0]))[0]
        cmds.setAttr(box + ".translate", 100.0, 0.0, 0.0, type="double3")
        cmds.file(save=True, type="mayaAscii")
        self.assertEqual(standin.state().messages[-1], "Sent to Studio: 12 triangles.")
        self.assertTrue(maths.close(studio.returned()["nodes"][0]["t"], (1.0, 0.0, 0.0), 1e-9))

        # The same save seen twice (Maya's callback with no new write) sends nothing.
        os.unlink(studio.back)
        for kind, callback in standin.state().callbacks:
            callback(None)
        self.assertIsNone(studio.returned())

        # Save As makes a separate copy and sends nothing.
        cmds.file(rename=os.path.join(studio.work, "copy.ma"))
        cmds.file(save=True, type="mayaAscii")
        self.assertIsNone(studio.returned())
        self.assertIn("warning: Bridge for Maya: " + edit_text("SEPARATE"), standin.state().messages)

        # Opened again with the same model, the kept file opens with the change.
        cmds.file(rename=path)
        cmds.file(save=True, type="mayaAscii")
        studio.new_job(box_scene(), job.EDIT)
        studio.open()
        box = cashel_maya.tree(cashel_maya.find_root(studio.job["objects"][0]))[0]
        self.assertTrue(maths.close(cmds.getAttr(box + ".translate")[0], (100.0, 0.0, 0.0), 1e-9))
        self.assertFalse([p for p in os.listdir(studio.work) if "-previous-" in p])

        # A newer model in Studio sets the old file aside and starts fresh.
        studio.new_job(box_scene(), job.EDIT, content="sha256:" + "b" * 64)
        messages = studio.open()
        self.assertIn("Your earlier Maya file doesn't match the model Studio has now, so it is kept beside this one, "
                      "with -previous- in its name.", messages)
        self.assertTrue(os.path.isfile(os.path.join(studio.work, f"hero-previous-{studio.hex}.ma")))
        box = cashel_maya.tree(cashel_maya.find_root(studio.job["objects"][0]))[0]
        self.assertTrue(maths.close(cmds.getAttr(box + ".translate")[0], (25.0, 50.0, -100.0), 1e-9))

    def test_a_save_over_another_windows_newer_one_is_stopped(self):
        studio = Studio(self, box_scene(), job.EDIT)
        studio.open()
        path = job.working_file(studio.work, "hero")
        cmds.file(save=True, type="mayaAscii")
        os.unlink(studio.back)

        # Another window saves the same file.
        with open(path, "rb") as file:
            theirs = file.read()
        os.utime(path, (1, 1))
        with self.assertRaises(RuntimeError):
            cmds.file(save=True, type="mayaAscii")
        self.assertIn("warning: Bridge for Maya: " + edit_text("NEWER"), standin.state().messages)
        with open(path, "rb") as file:
            self.assertEqual(file.read(), theirs)
        self.assertIsNone(studio.returned())

        # This window's copy can go elsewhere, and theirs can be opened and carried on.
        cmds.file(rename=os.path.join(studio.work, "copy.ma"))
        cmds.file(save=True, type="mayaAscii")
        cmds.file(path, open=True, force=True, executeScriptNodes=False)
        cmds.file(save=True, type="mayaAscii")
        self.assertIsNotNone(studio.returned())

    def test_a_broken_group_warns_and_keeps_studio_as_it_was(self):
        studio = Studio(self, box_scene(), job.EDIT)
        studio.open()
        root = cashel_maya.find_root(studio.job["objects"][0])
        cmds.delete([c for c in cmds.listRelatives(root, children=True, fullPath=True)])
        cmds.file(save=True, type="mayaAscii")
        self.assertIsNone(studio.returned())
        self.assertIn("warning: Bridge for Maya: Put the model's mesh inside its linked group, then save again.",
                      standin.state().messages)

    def test_a_bad_hand_off_opens_nothing(self):
        studio = Studio(self, box_scene(), job.EDIT, {"weld": 1})
        messages = studio.open()
        self.assertIn("warning: Bridge for Maya: This tool has no setting called weld.", messages)
        self.assertFalse(os.path.exists(job.working_file(studio.work, "hero")))


def edit_text(name):
    sys.path.insert(0, str(SCRIPTS))
    return runpy.run_path(str(SCRIPTS / "edit.py"), run_name="edit_text")[name]


class Package(unittest.TestCase):
    def manifest(self):
        return json.loads((PLUGIN / "cashel-plugin.json").read_text())

    def test_adapters_follow_the_kit(self):
        for part in [p for p in self.manifest()["studio_parts"] if p["kind"] == "bridge"]:
            adapter = json.loads((PLUGIN / part["adapter"]).read_text())
            with self.subTest(adapter=part["id"]):
                self.assertLessEqual(set(adapter), {"app", "find", "version", "least", "job", "open", "script",
                                                    "sends", "brings", "get", "seconds"})
                self.assertEqual(set(adapter["find"]), {"macos", "windows", "linux"})
                self.assertEqual(adapter["script"], "py")
                self.assertEqual((adapter["sends"], adapter["brings"]), (["glb"], ["glb"]))
                self.assertTrue(adapter["get"].startswith("https://"))
                self.assertLessEqual(adapter["seconds"], 600)
                for way in ("job", "open"):
                    if way not in adapter:
                        continue
                    args = adapter[way]
                    self.assertTrue(1 <= len(args) <= 32)
                    self.assertTrue(any(a == "${script}" or "CASHEL_BRIDGE_SCRIPT" in a for a in args))
                    for arg in args:
                        for found in re.finditer(r"\$\{[a-z]+\}", arg):
                            self.assertEqual(arg, found.group(0), "a stand-in is only ever a whole argument")
        self.assertEqual(json.loads((SCRIPTS / "bridge.json").read_text())["open"][-1],
                         json.loads((SCRIPTS / "bridge.json").read_text())["job"][-1])

    def test_tools_and_their_settings_agree(self):
        manifest = self.manifest()
        bridges = {p["id"] for p in manifest["studio_parts"] if p["kind"] == "bridge"}
        tools = [p for p in manifest["studio_parts"] if p["kind"] == "tool"]
        self.assertEqual({t["id"] for t in tools},
                         {"edit_in_maya", "clean_up_model", "rename_bones", "bake_animation", "update_from_maya"})
        for tool in tools:
            with self.subTest(tool=tool["id"]):
                self.assertIn(tool["bridge"], bridges)
                self.assertEqual(tool.get("app") == "open", tool["id"] == job.EDIT)
                self.assertEqual(tool["bridge"], "maya" if tool["id"] == job.EDIT else "mayapy")
                source = (PLUGIN / tool["script"]).read_text()
                self.assertIn(f'"{tool["id"]}"' if tool["id"] != job.EDIT else "job.EDIT", source)
                schema = json.loads((PLUGIN / tool["input"]).read_text())
                self.assertFalse(schema["additionalProperties"])
                found = re.search(r"job\.known\([^,]+, \(([^)]*)\)\)", source)
                keys = set(re.findall(r'"([a-z_]+)"', found.group(1)))
                self.assertEqual(set(schema["properties"]), keys | {"asset"})
        self.assertTrue(any(f["socket"] == "assistant.commands" for t in tools if t["id"] != job.EDIT
                            for f in t["faces"]))

    def test_docs_name_every_tool(self):
        docs = "".join(p.read_text() for p in (PLUGIN / "docs").glob("*.md"))
        skill = (PLUGIN / "skills" / "maya-bridge" / "SKILL.md").read_text()
        for tool in [p["id"] for p in self.manifest()["studio_parts"] if p["kind"] == "tool"]:
            self.assertIn(tool, docs)
            self.assertIn(tool, skill)

    def test_no_engine_or_maya_code(self):
        for path in SCRIPTS.glob("*.py"):
            text = path.read_text()
            self.assertTrue(text.startswith("# Copyright (c) 2026 Cashel."), path.name)
            self.assertNotIn("cashel-game-engine", text)
            self.assertNotIn("Autodesk, Inc. All rights", text)


if __name__ == "__main__":
    unittest.main()
