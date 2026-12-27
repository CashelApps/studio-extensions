"""Tests for the Marvelous Designer bridge, run over an in-memory Marvelous Designer."""

import contextlib
import importlib
import io
import json
import math
import os
from pathlib import Path
import runpy
import shutil
import struct
import sys
import tempfile
import unittest

# The plugin folder must stay free of __pycache__ (first_party.py refuses it).
sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / "first-party" / "marvelous-designer-bridge"
HELPERS = PLUGIN / "marvelous"
sys.path.insert(0, str(Path(__file__).resolve().parent))

from marvelous_standin import Marvelous  # noqa: E402
from own_modules import OwnModules  # noqa: E402

OWN = OwnModules(HELPERS)
setUpModule, tearDownModule = OWN.set_up, OWN.leave
with OWN:
    import cashel_fit as fit
    import cashel_glb as glb
    import cashel_job as job
    import cashel_marvelous as md_side
    import cashel_obj as obj

JOB = "0123456789abcdef01234567"
GARMENT = {"name": "Shirt", "points": [(0, 1, 0), (1, 1, 0), (0, 2, 0)], "normals": [(0, 0, 1)] * 3,
           "uvs": None, "triangles": [(0, 1, 2)], "influences": [[(1, 1.0)]] * 3,
           "colour": (1.0, 0.0, 0.0, 1.0), "picture": None}
GAME = "game1"
ASSET = "hero"


def box(low, high):
    """A box's 8 corners and 12 triangles, facing out."""
    (x0, y0, z0), (x1, y1, z1) = low, high
    points = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    faces = [(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1),
             (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)]
    return points, faces


def turn_z(angle):
    return [0.0, 0.0, math.sin(angle / 2), math.cos(angle / 2)]


def character(chest_turn=0.0, skinned=True, extra_unused=False):
    """A two-box character: the lower box on the hips bone, the upper on the chest bone."""
    lower, lower_faces = box((-0.25, 0.0, -0.15), (0.25, 1.0, 0.15))
    upper, upper_faces = box((-0.25, 1.0, -0.15), (0.25, 2.0, 0.15))
    points = lower + upper
    faces = lower_faces + [(a + 8, b + 8, c + 8) for a, b, c in upper_faces]
    joints = [(0, 0, 0, 0)] * 8 + [(1, 0, 0, 0)] * 8
    weights = [(1.0, 0.0, 0.0, 0.0)] * 16
    binary = bytearray()
    views, accessors = [], []

    def add(values, letter, kind, ctype, bounds=False):
        flat = [v for value in values for v in value]
        binary.extend(b"\x00" * (-len(binary) % 4))
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(flat) * struct.calcsize(letter)})
        binary.extend(struct.pack("<%d%s" % (len(flat), letter), *flat))
        accessor = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(values), "type": kind}
        if bounds:
            accessor["min"] = [min(v[n] for v in values) for n in range(3)]
            accessor["max"] = [max(v[n] for v in values) for n in range(3)]
        accessors.append(accessor)
        return len(accessors) - 1

    attributes = {"POSITION": add(points, "f", "VEC3", 5126, True)}
    if skinned:
        attributes["JOINTS_0"] = add(joints, "H", "VEC4", 5123)
        attributes["WEIGHTS_0"] = add(weights, "f", "VEC4", 5126)
    indices = add([(i,) for f in faces for i in f], "H", "SCALAR", 5123)
    # Bind pose: hips at y 0.5, chest at y 1.5 in the world.
    binds = add([(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -0.5, 0, 1),
                 (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -1.5, 0, 1)], "f", "MAT4", 5126)
    if extra_unused:
        add([(9.0, 9.0, 9.0)], "f", "VEC3", 5126)
    nodes = [
        {"name": "root", "children": [1]},
        {"name": "hips", "translation": [0, 0.5, 0], "children": [2]},
        {"name": "chest", "translation": [0, 1.0, 0], "rotation": turn_z(chest_turn)},
        {"name": "body", "mesh": 0},
    ]
    if skinned:
        nodes[3]["skin"] = 0
    doc = {
        "asset": {"version": "2.0", "generator": "test"},
        "scene": 0,
        "scenes": [{"nodes": [0, 3]}],
        "nodes": nodes,
        "meshes": [{"name": "body", "primitives": [{"attributes": attributes, "indices": indices, "material": 0}]}],
        "materials": [{"name": "skin", "pbrMetallicRoughness": {"baseColorFactor": [1, 0.8, 0.7, 1]}}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(binary)}],
    }
    if skinned:
        doc["skins"] = [{"joints": [1, 2], "inverseBindMatrices": binds}]
    else:
        doc["accessors"] = accessors
    model = glb.Model(doc, bytes(binary))
    return glb.save_bytes(model)


class Place:
    """A Studio root with one job folder and the game's work folder."""

    def __init__(self, tool="dress_in_marvelous", arguments=None, content="c1", glb_bytes=None, job_id=JOB):
        self.scratch = tempfile.mkdtemp()
        self.root = os.path.realpath(self.scratch)
        self.work = os.path.join(self.root, "work", job.PLUGIN, GAME)
        os.makedirs(self.work, exist_ok=True)
        self.new_job(tool, arguments, content, glb_bytes, job_id)

    def new_job(self, tool="dress_in_marvelous", arguments=None, content="c1", glb_bytes=None, job_id=JOB):
        self.folder = os.path.join(self.root, "jobs", job_id)
        os.makedirs(os.path.join(self.folder, "out"), exist_ok=True)
        os.makedirs(os.path.join(self.folder, "back"), exist_ok=True)
        with open(os.path.join(self.folder, "out", ASSET + ".glb"), "wb") as file:
            file.write(glb_bytes or character())
        entry = {"kind": "model", "asset": ASSET, "link": GAME + "/" + ASSET, "file": "out/%s.glb" % ASSET,
                 "back": "back/%s.glb" % ASSET, "name": "Hero"}
        if content is not None:
            entry["content"] = content
        self.job = {"layout": 1, "plugin": job.PLUGIN, "job": job_id, "tool": tool, "way": "open",
                    "game": GAME, "arguments": arguments or {}, "objects": [entry], "work": self.work}
        self.write_job()
        self.env = {"CASHEL_BRIDGE_JOB": self.folder}

    def write_job(self):
        with open(os.path.join(self.folder, "job.json"), "w") as file:
            json.dump(self.job, file)

    @property
    def back(self):
        return os.path.join(self.folder, "back", ASSET + ".glb")

    def studio_brings_back(self, content):
        """What Studio does with a save: take the file in and note its new content."""
        with open(self.back, "rb") as file:
            data = file.read()
        with open(os.path.join(self.work, ASSET + ".studio.json"), "w") as file:
            json.dump({"content": content}, file)
        return data

    def close(self):
        shutil.rmtree(self.scratch, ignore_errors=True)


def skinned_world(model, node_index, values=None):
    """Each point of a skinned node's mesh, posed at rest, as the engine would draw it."""
    world = glb.worlds(model)
    node = model.list("nodes")[node_index]
    matrices = glb.joint_matrices(model, node["skin"], world)
    primitive = model.list("meshes")[node["mesh"]]["primitives"][0]
    points = model.accessor(primitive["attributes"]["POSITION"])
    joints = model.accessor(primitive["attributes"]["JOINTS_0"])
    weights = model.accessor(primitive["attributes"]["WEIGHTS_0"])
    out = []
    for p, j, w in zip(points, joints, weights):
        out.append(glb.point(glb.blend((matrices[n], v) for n, v in zip(j, w) if v > 0), p))
    return out


def clothes_nodes(model):
    return [n for n, node in enumerate(model.list("nodes")) if glb.is_clothes(node)]


class Bridge(unittest.TestCase):
    def setUp(self):
        self.place = Place()
        self.md = Marvelous()

    def tearDown(self):
        self.place.close()

    def press(self, md=None):
        return md_side.run(md or self.md, self.place.env, home=self.place.root)

    def dress(self):
        first = self.press()
        self.assertIn("as an avatar", first)
        self.md.sew_shirt()
        return self.press()

    def test_first_press_brings_the_body_in_millimetres_as_an_avatar(self):
        words = self.press()
        self.assertIn("run the script again", words)
        self.assertIn(("ImportOBJ", 0, False), self.md.calls)
        ys = [p[1] for p in self.md.scene.avatar]
        self.assertAlmostEqual(min(ys), 0.0, places=3)
        self.assertAlmostEqual(max(ys), 2000.0, places=3)
        self.assertTrue(os.path.isfile(os.path.join(self.place.work, ASSET + ".zprj")))
        self.assertFalse(os.path.exists(self.place.back))
        note = json.loads(Path(self.place.work, ASSET + ".studio.json").read_text())
        self.assertEqual(note, {"content": "c1"})

    def test_second_press_sends_the_clothes_skinned_to_the_bones(self):
        words = self.dress()
        self.assertIn("Sent 1 piece of clothing", words)
        model = glb.load(self.place.back)
        found = clothes_nodes(model)
        self.assertEqual(len(found), 1)
        node = model.list("nodes")[found[0]]
        self.assertEqual(node["skin"], 0)
        primitive = model.list("meshes")[node["mesh"]]["primitives"][0]
        joints = model.accessor(primitive["attributes"]["JOINTS_0"])
        weights = model.accessor(primitive["attributes"]["WEIGHTS_0"])
        # The shirt is on the upper box, which only the chest bone moves.
        for j, w in zip(joints, weights):
            self.assertEqual(j[0], 1)
            self.assertAlmostEqual(w[0], 1.0, places=5)
            self.assertAlmostEqual(sum(w), 1.0, places=5)
        # 2 pieces x 3 x 5 quads, two triangles each.
        indices = model.accessor(primitive["indices"])
        self.assertEqual(len(indices), 2 * 15 * 2 * 3)
        material = model.list("materials")[primitive["material"]]
        self.assertTrue(material["doubleSided"])
        # Every other part is as it was.
        original = glb.Model(*_parts(character()))
        self.assertEqual(model.accessor(model.list("meshes")[0]["primitives"][0]["attributes"]["POSITION"]),
                         original.accessor(original.list("meshes")[0]["primitives"][0]["attributes"]["POSITION"]))
        self.assertEqual(model.list("skins"), original.list("skins"))

    def test_clothes_land_where_they_were_made_on_the_body(self):
        self.dress()
        model = glb.load(self.place.back)
        drawn = skinned_world(model, clothes_nodes(model)[0])
        made = [(x / 1000, y / 1000, z / 1000) for piece in self.md.scene.pieces for x, y, z in piece["points"]]
        self.assertEqual(len(drawn), len(made))
        for a, b in zip(_sorted(drawn), _sorted(made)):
            for n in range(3):
                self.assertAlmostEqual(a[n], b[n], places=4)

    def test_a_bent_rest_pose_still_lands_where_made(self):
        self.place.close()
        self.place = Place(glb_bytes=character(chest_turn=0.5))
        self.dress()
        model = glb.load(self.place.back)
        drawn = skinned_world(model, clothes_nodes(model)[0])
        made = [(x / 1000, y / 1000, z / 1000) for piece in self.md.scene.pieces for x, y, z in piece["points"]]
        for a, b in zip(_sorted(drawn), _sorted(made)):
            for n in range(3):
                self.assertAlmostEqual(a[n], b[n], places=4)

    def test_body_set_on_the_ground_or_in_another_unit_is_put_back(self):
        for md in (Marvelous(ground=True, unit=1.0), Marvelous(unit=10.0)):
            with self.subTest(unit=md.unit):
                self.place.close()
                self.place = Place(glb_bytes=character())
                self.md = md
                # Move the character up so setting it on the ground moves it.
                self.place.new_job(glb_bytes=_lifted(0.3))
                self.dress()
                model = glb.load(self.place.back)
                drawn = skinned_world(model, clothes_nodes(model)[0])
                low = min(p[1] for p in drawn)
                # The shirt starts a tenth of the way up the upper half: 1.3 + 0.1 m.
                self.assertAlmostEqual(low, 1.4, places=3)

    def test_a_body_changed_in_marvelous_is_refused(self):
        self.md = Marvelous(squash=0.5)
        self.press()
        self.md.sew_shirt()
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("changed or moved", str(caught.exception))
        self.assertFalse(os.path.exists(self.place.back))

    def test_sending_again_replaces_the_earlier_clothes(self):
        self.dress()
        data = self.place.studio_brings_back("c2")
        self.md = Marvelous()
        self.place.new_job(content="c2", glb_bytes=data, job_id="1123456789abcdef01234567")
        words = self.press()
        self.assertIn("kept project is open again", words)
        self.assertIn(("ImportZprj", False), self.md.calls)
        # The avatar is the body without the earlier clothes.
        self.assertEqual(len(self.md.scene.avatar), 16)
        self.md.Simulate(10)
        self.press()
        model = glb.load(self.place.back)
        self.assertEqual(len(clothes_nodes(model)), 1)
        self.assertEqual(len(model.list("meshes")), 2)
        self.assertEqual(len(model.list("materials")), 2)
        # Nothing the earlier clothes used is left in the file.
        used_views = {a["bufferView"] for a in model.list("accessors")}
        self.assertEqual(used_views, set(range(len(model.list("bufferViews")))))

    def test_a_changed_character_starts_fresh_and_keeps_the_old_project(self):
        self.dress()
        self.place.new_job(content="c9", job_id="2123456789abcdef01234567")
        self.md = Marvelous()
        words = self.press()
        self.assertIn("-previous-", words)
        self.assertTrue(os.path.isfile(os.path.join(
            self.place.work, ASSET + "-previous-2123456789abcdef01234567.zprj")))
        self.assertIn("NewProject", self.md.calls)

    def test_unskinned_model_gets_clothes_in_place(self):
        self.place.close()
        self.place = Place(glb_bytes=character(skinned=False))
        self.dress()
        model = glb.load(self.place.back)
        node = model.list("nodes")[clothes_nodes(model)[0]]
        self.assertNotIn("skin", node)
        primitive = model.list("meshes")[node["mesh"]]["primitives"][0]
        self.assertNotIn("JOINTS_0", primitive["attributes"])

    def test_textured_fabric_is_carried_into_the_file(self):
        self.press()
        self.md.sew_shirt(picture=True)
        self.press()
        model = glb.load(self.place.back)
        node = model.list("nodes")[clothes_nodes(model)[0]]
        primitive = model.list("meshes")[node["mesh"]]["primitives"][0]
        material = model.list("materials")[primitive["material"]]
        texture = model.list("textures")[material["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
        self.assertEqual(model.list("images")[texture["source"]]["mimeType"], "image/png")
        self.assertIn("TEXCOORD_0", primitive["attributes"])

    def kept(self, part):
        return sorted(name for name in os.listdir(self.place.work) if part in name)

    def test_clothes_already_in_the_window_are_never_replaced(self):
        self.md.scene.avatar = [(0.0, 0.0, 0.0), (1.0, 2.0, 1.0)]
        self.md.sew_shirt()
        for tool in ("dress_in_marvelous", "kept"):
            with self.subTest(tool=tool):
                before = self.md.scene
                with self.assertRaises(job.Problem) as caught:
                    self.press()
                self.assertIn("already clothes in this window", str(caught.exception))
                self.assertIs(self.md.scene, before)
                self.assertNotIn("NewProject", self.md.calls)
                self.assertNotIn(("ImportZprj", False), self.md.calls)
                # The same with a project kept from an earlier session.
                Path(self.place.work, ASSET + ".zprj").write_text(json.dumps(before.to_json()))
                Path(self.place.work, ASSET + ".studio.json").write_text('{"content": "c1"}')
        # Once the person starts a new project, the same window carries on.
        self.md.NewProject()
        self.assertIn("kept project is open again", self.press())

    def test_a_second_window_does_not_make_the_first_open_the_project_again(self):
        self.press()
        first = dict(self.place.env)
        other = Marvelous()
        self.place.new_job(job_id="8123456789abcdef01234567")
        self.assertIn("kept project is open again", self.press(other))
        self.md.sew_shirt()
        words = md_side.run(self.md, first, home=self.place.root)
        self.assertIn("Sent 1 piece", words)
        self.assertEqual(len(self.md.scene.pieces), 2)

    def test_the_project_a_session_opened_is_kept_beside_the_new_one(self):
        self.dress()
        self.assertEqual(self.kept("-previous-"), [])
        opened = Path(self.place.work, ASSET + ".zprj").read_text()
        data = self.place.studio_brings_back("c2")
        self.md = Marvelous()
        self.place.new_job(tool="drape_clothes", content="c2", glb_bytes=data, job_id="9123456789abcdef01234567")
        self.press()
        name = ASSET + "-previous-9123456789abcdef01234567.zprj"
        self.assertEqual(self.kept("-previous-"), [name])
        self.assertEqual(Path(self.place.work, name).read_text(), opened)
        self.assertNotEqual(Path(self.place.work, ASSET + ".zprj").read_text(), opened)
        # Another send in the same window leaves that copy as it is.
        self.press()
        self.assertEqual(Path(self.place.work, name).read_text(), opened)
        self.assertEqual(self.kept("-unsent-"), [])

    def test_another_windows_clothes_project_is_kept(self):
        self.press()
        first, mine = dict(self.place.env), self.md
        other = Marvelous()
        self.place.new_job(job_id="8123456789abcdef01234567")
        self.press(other)
        other.sew_shirt()
        self.press(other)
        theirs = Path(self.place.work, ASSET + ".zprj").read_text()
        before = self.kept("-previous-")
        mine.sew_shirt()
        words = md_side.run(mine, first, home=self.place.root)
        self.assertIn("Another window kept a clothes project", words)
        added = [name for name in self.kept("-previous-") if name not in before]
        self.assertEqual(len(added), 1)
        self.assertEqual(Path(self.place.work, added[0]).read_text(), theirs)
        # Sending again from the same window sets nothing more aside.
        self.assertNotIn("Another window", md_side.run(mine, first, home=self.place.root))
        self.assertEqual(self.kept("-previous-"), sorted(before + added))

    def test_clothes_that_never_reached_studio_are_kept(self):
        self.press()
        self.md.sew_shirt()
        kept = Path(self.place.work, ASSET + ".zprj").read_text()

        def stops(*_):
            raise KeyboardInterrupt
        real, md_side.fit.fit = md_side.fit.fit, stops
        try:
            with self.assertRaises(KeyboardInterrupt):
                self.press()
        finally:
            md_side.fit.fit = real
        self.assertEqual(Path(self.place.work, ASSET + ".zprj").read_text(), kept)
        unsent = self.kept("-unsent-")
        self.assertEqual(len(unsent), 1)
        self.assertEqual(len(json.loads(Path(self.place.work, unsent[0]).read_text())["pieces"]), 2)
        self.md = Marvelous()
        self.place.new_job(job_id="a123456789abcdef01234567")
        self.assertIn("-unsent- in the name", self.press())
        self.assertEqual(self.kept("-unsent-"), unsent)

    def test_names_cant_format_the_message_box(self):
        self.fabric_job({"colour": "#112233", "pieces": ["<img src=x>&amp;"]})
        words = md_side.press(self.md, self.place.env, home=self.place.root)
        self.assertIn("There is no pattern piece called", words)
        self.assertEqual(self.md.messages, [words])
        for mark in "<>&":
            self.assertNotIn(mark, words)
        self.assertLessEqual(len(md_side.shown("x\n" * 5000)), md_side.MOST_WORDS)

    def test_no_clothes_is_refused(self):
        self.press()
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("no clothes", str(caught.exception))

    def test_drape_needs_dressed_character(self):
        self.place.new_job(tool="drape_clothes")
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("Dress the character", str(caught.exception))

    def test_drape_opens_the_kept_project_simulates_and_sends(self):
        self.dress()
        self.place.studio_brings_back("c2")
        self.md = Marvelous()
        self.place.new_job(tool="drape_clothes", content="c2", arguments={"steps": 400, "quality": "fast"},
                           glb_bytes=Path(self.place.back).read_bytes(), job_id="3123456789abcdef01234567")
        words = self.press()
        self.assertIn("Draped the clothes for 400 steps at fast quality", words)
        self.assertIn(("SetSimulationQuality", 3, 1), self.md.calls)
        self.assertIn(("Simulate", 400), self.md.calls)
        self.assertIn("Sent 1 piece", words)

    def test_drape_refuses_bad_settings(self):
        self.dress()
        self.place.studio_brings_back("c2")
        for arguments, words in (({"steps": 0}, "between 1 and 3000"), ({"quality": "best"}, "Choose one of"),
                                 ({"speed": 1}, "no setting called speed")):
            with self.subTest(arguments=arguments):
                self.place.new_job(tool="drape_clothes", content="c2", arguments=arguments,
                                   job_id="4123456789abcdef01234567")
                with self.assertRaises(job.Problem) as caught:
                    self.press(Marvelous())
                self.assertIn(words, str(caught.exception))

    def test_colour_on_named_pieces_leaves_the_others_alone(self):
        self.fabric_job({"colour": "#ff0000", "pieces": ["Front"], "steps": 0})
        self.press()
        front, back = self.md.scene.pieces
        self.assertNotEqual(front["fabric"], back["fabric"])
        self.assertEqual(self.md.scene.fabrics[front["fabric"]]["colour"], [1.0, 0.0, 0.0, 1.0])
        self.assertNotEqual(self.md.scene.fabrics[back["fabric"]]["colour"][:3], [1.0, 0.0, 0.0])
        self.assertEqual([f for f in os.listdir(self.place.work) if "fabric-copy" in f], [])
        model = glb.load(self.place.back)
        reds = [m["pbrMetallicRoughness"]["baseColorFactor"][:3] == [1.0, 0.0, 0.0]
                for m in model.list("materials") if glb.is_clothes(m)]
        self.assertEqual(sorted(reds), [False, True])

    def test_a_failed_project_save_sends_nothing_and_keeps_the_older_project(self):
        self.dress()
        data = self.place.studio_brings_back("c2")
        project = os.path.join(self.place.work, ASSET + ".zprj")
        with open(project, "rb") as file:
            kept = file.read()
        os.remove(self.place.back)
        self.md = Marvelous()
        self.md.fail_save = True
        self.place.new_job(tool="drape_clothes", content="c2", glb_bytes=data, job_id="7123456789abcdef01234567")
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("couldn't save the project", str(caught.exception))
        self.assertFalse(os.path.exists(self.place.back))
        with open(project, "rb") as file:
            self.assertEqual(file.read(), kept)

    def test_clothes_with_no_uvs_or_normals_still_come_back_lit(self):
        self.md.bare = True
        self.dress()
        model = glb.load(self.place.back)
        for node in clothes_nodes(model):
            attributes = model.list("meshes")[model.list("nodes")[node]["mesh"]]["primitives"][0]["attributes"]
            self.assertNotIn("TEXCOORD_0", attributes)
            normals = model.accessor(attributes["NORMAL"])
            self.assertTrue(all(abs(math.sqrt(sum(v * v for v in n)) - 1) < 1e-4 for n in normals))

    def test_press_leaves_the_line_for_studio(self):
        md_side.press(self.md, self.place.env, home=self.place.root)
        with open(os.path.join(self.place.folder, "said.json")) as file:
            self.assertIn("as an avatar", json.load(file)["says"])
        md_side.press(self.md, self.place.env, home=self.place.root)
        with open(os.path.join(self.place.folder, "said.json")) as file:
            self.assertIn("no clothes", json.load(file)["problem"])

    def fabric_library(self, names):
        folder = os.path.join(self.place.root, "Documents", "Marvelous Designer", "Assets", "Fabric")
        os.makedirs(folder, exist_ok=True)
        for name in names:
            open(os.path.join(folder, name + ".zfab"), "wb").close()

    def fabric_job(self, arguments):
        self.dress()
        self.place.studio_brings_back("c2")
        self.md = Marvelous()
        self.place.new_job(tool="set_fabric", content="c2", arguments=arguments, job_id="5123456789abcdef01234567")

    def test_set_fabric_from_the_library_with_a_colour(self):
        self.fabric_library(["V2_Woven_Denim_1", "Denim_Stretch_Heavy", "Silk_Satin"])
        self.fabric_job({"fabric": "denim", "colour": "#3A5F8C", "pieces": ["front"]})
        words = self.press()
        self.assertIn("Put V2_Woven_Denim_1 on 1 pattern piece in #3a5f8c", words)
        self.assertEqual(self.md.scene.pieces[0]["fabric"], 1)
        self.assertEqual(self.md.scene.pieces[1]["fabric"], 0)
        self.assertEqual(self.md.scene.fabrics[1]["colour"][:3], [0x3a / 255, 0x5f / 255, 0x8c / 255])
        model = glb.load(self.place.back)
        colours = sorted(m["pbrMetallicRoughness"]["baseColorFactor"][2] for m in model.list("materials")
                         if glb.is_clothes(m))
        self.assertEqual(len(colours), 2)

    def test_set_fabric_names_what_it_cant_find(self):
        self.fabric_library(["Silk_Satin", "Leather_Lamb"])
        self.fabric_job({"fabric": "denim"})
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("No fabric in the library is called denim. Some that are: Leather_Lamb, Silk_Satin", str(caught.exception))
        self.place.new_job(tool="set_fabric", content="c2", arguments={"colour": "#112233", "pieces": ["Collar"]},
                           job_id="6123456789abcdef01234567")
        with self.assertRaises(job.Problem) as caught:
            self.press(Marvelous())
        self.assertIn("no pattern piece called Collar. The pieces are: Front, Back", str(caught.exception))

    def test_colour_only_changes_the_pieces_fabric(self):
        self.fabric_job({"colour": "ff0000", "steps": 0})
        words = self.press()
        self.assertIn("Coloured the fabric of 2 pattern pieces in #ff0000", words)
        self.assertEqual(self.md.scene.fabrics[0]["colour"], [1.0, 0.0, 0.0, 1.0])
        self.assertNotIn(("Simulate", 0), self.md.calls)
        for bad in ("red", "#12345", "#gg0000"):
            with self.subTest(colour=bad):
                with self.assertRaises(job.Problem):
                    md_side.colour_of(bad)

    def test_old_marvelous_is_refused(self):
        with self.assertRaises(job.Problem) as caught:
            self.press(Marvelous(major=2024))
        self.assertEqual(str(caught.exception), md_side.OLDEST_WORDS)

    def test_a_marvelous_not_opened_by_studio_says_so(self):
        with self.assertRaises(job.Problem) as caught:
            md_side.run(self.md, {}, home=self.place.root)
        self.assertIn("wasn't opened by Cashel Studio", str(caught.exception))

    def test_the_hand_off_is_checked(self):
        for change in ({"plugin": "cashel.other"}, {"way": "job"}, {"tool": "lighten"}, {"game": "../x"}):
            with self.subTest(change=change):
                saved = dict(self.place.job)
                self.place.job.update(change)
                self.place.write_job()
                with self.assertRaises(job.Problem):
                    self.press()
                self.place.job = saved
                self.place.write_job()
        # A link in the work folder is refused, not followed.
        os.symlink(os.path.join(self.place.root, "elsewhere.zprj"), os.path.join(self.place.work, ASSET + ".zprj"))
        with self.assertRaises(job.Problem):
            self.press()

    def test_external_buffers_are_refused(self):
        model = glb.Model(*_parts(character()))
        model.doc["buffers"][0]["uri"] = "../../secret.bin"
        self.place.new_job(glb_bytes=glb.save_bytes(model))
        with self.assertRaises(job.Problem) as caught:
            self.press()
        self.assertIn("self-contained", str(caught.exception))

    def test_a_failed_export_sends_nothing(self):
        self.press()
        self.md.sew_shirt()
        self.md.fail_export = True
        with self.assertRaises(job.Problem):
            self.press()
        self.assertFalse(os.path.exists(self.place.back))
        self.assertFalse(os.path.exists(os.path.join(self.place.work, ASSET + "-export")))

    def test_press_shows_words_in_a_message_box(self):
        md_side.press(self.md, self.place.env, home=self.place.root)
        self.assertIn("as an avatar", self.md.messages[-1])
        md_side.press(self.md, {}, home=self.place.root)
        self.assertIn("wasn't opened by Cashel Studio", self.md.messages[-1])

    def test_run_script_works_without_a_file_name(self):
        """The Python Editor may run the script's text: Studio's settings point at the helpers."""
        modules = {name: self.md for name in ("ApiTypes", "export_api", "fabric_api", "import_api",
                                               "pattern_api", "utility_api")}
        saved_env = dict(os.environ)
        saved_argv = list(sys.argv)
        saved_modules = {name: sys.modules.get(name) for name in modules}
        try:
            sys.modules.update(modules)
            os.environ["CASHEL_BRIDGE_JOB"] = self.place.folder
            os.environ.pop("CASHEL_BRIDGE_SCRIPT", None)
            os.environ.pop("CASHEL_BRIDGE_PLUGIN", None)
            code = (HELPERS / "run.py").read_text()
            # Nothing says where the helpers are: the person is told how to run it.
            sys.argv = ["Marvelous Designer"]
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                exec(compile(code, "<python editor>", "exec"), {"__name__": "__main__"})
            self.assertIn("Plug-in Manager", out.getvalue())
            self.assertEqual(self.md.messages, [])
            # The program was opened with run.py, as Studio opens it.
            sys.argv = ["Marvelous Designer", str(HELPERS / "run.py")]
            exec(compile(code, "<python editor>", "exec"), {"__name__": "__main__"})
            self.assertIn("as an avatar", self.md.messages[-1])
            # Or Studio's setting names the script (engine #7575).
            sys.argv = ["Marvelous Designer"]
            os.environ["CASHEL_BRIDGE_SCRIPT"] = str(HELPERS / "run.py")
            exec(compile(code, "<python editor>", "exec"), {"__name__": "__main__"})
            self.assertIn("no clothes", self.md.messages[-1])
            runpy.run_path(str(HELPERS / "run.py"), run_name="__main__")
            self.assertIn("no clothes", self.md.messages[-1])
        finally:
            sys.argv = saved_argv
            os.environ.clear()
            os.environ.update(saved_env)
            for name, module in saved_modules.items():
                if module is None:
                    sys.modules.pop(name, None)
                else:
                    sys.modules[name] = module


class Parts(unittest.TestCase):
    def test_closest_point_on_a_triangle(self):
        a, b, c = (0, 0, 0), (1, 0, 0), (0, 1, 0)
        for p, want in (((0.2, 0.2, 1), (0.6, 0.2, 0.2)), ((-1, -1, 0), (1, 0, 0)), ((2, 0, 0), (0, 1, 0)),
                        ((0.5, -1, 0), (0.5, 0.5, 0)), ((1, 1, 0), (0, 0.5, 0.5))):
            weights, _ = fit.closest_on_triangle(p, a, b, c)
            for got, expected in zip(weights, want):
                self.assertAlmostEqual(got, expected)

    def test_grid_finds_the_same_triangle_as_trying_all(self):
        points, faces = box((-1, -1, -1), (1, 1, 1))
        lower, lower_faces = box((-1, -3, -1), (1, -1, 1))
        points += lower
        faces += [(a + 8, b + 8, c + 8) for a, b, c in lower_faces]
        grid = fit.Grid(points, faces)
        for p in ((0.1, 0.2, 3.0), (5, 5, 5), (0, -2, 0.99), (-0.9, -1.1, 0), (0, 0, 0), (40, -40, 2)):
            index, _ = grid.nearest(p)
            best = min(fit.closest_on_triangle(p, *(points[i] for i in f))[1] for f in faces)
            got = fit.closest_on_triangle(p, *(points[i] for i in faces[index]))[1]
            self.assertAlmostEqual(got, best)

    def test_a_body_too_big_to_dress_is_refused_before_it_is_read(self):
        model = glb.Model(*_parts(character()))
        model.doc["nodes"] += [{"mesh": 0, "skin": 0} for _ in range(3)]
        real = glb.MOST_POINTS, glb.MOST_TRIANGLES
        points = len(glb.body(model).points)
        try:
            glb.MOST_POINTS = points - 1
            with self.assertRaises(job.Problem) as caught:
                glb.body(model)
            self.assertEqual(str(caught.exception), glb.TOO_BIG)
            glb.MOST_POINTS, glb.MOST_TRIANGLES = points, 40
            with self.assertRaises(job.Problem) as caught:
                glb.body(model)
            self.assertEqual(str(caught.exception), glb.TOO_BIG)
        finally:
            glb.MOST_POINTS, glb.MOST_TRIANGLES = real

    def test_large_triangles_cant_fill_the_memory(self):
        points = [(0.0, 0.0, 0.0), (1.0, 1.0, 0.0), (0.0, 1.0, 1.0)]
        fit.Grid(points, [(0, 1, 2)] * 10)
        with self.assertRaises(job.Problem) as caught:
            real, fit.MOST_PLACES = fit.MOST_PLACES, 500_000
            try:
                fit.Grid(points, [(0, 1, 2)] * 10)
            finally:
                fit.MOST_PLACES = real
        self.assertIn("too many large triangles", str(caught.exception))

    def test_obj_faces_split_by_material_with_negative_indices(self):
        folder = tempfile.mkdtemp()
        try:
            folder = os.path.realpath(folder)
            path = os.path.join(folder, "c.obj")
            with open(path, "w") as file:
                file.write("mtllib c.mtl\nv 0 0 0\nv 1 0 0\nv 1 1 0\nv 0 1 0\nusemtl A\nf 1 2 3 4\n"
                           "usemtl B\nf -4 -2 -1\n")
            with open(os.path.join(folder, "c.mtl"), "w") as file:
                file.write("newmtl A\nKd 1 0 0\nd 0.5\nmap_Kd ../../../etc/passwd\nnewmtl B\nKd 0 1 0\n")
            pieces = obj.read_clothes(path)
            self.assertEqual([p["name"] for p in pieces], ["A", "B"])
            self.assertEqual(len(pieces[0]["triangles"]), 2)
            self.assertEqual(pieces[0]["colour"], (1.0, 0.0, 0.0, 0.5))
            self.assertIsNone(pieces[0]["picture"])
            self.assertEqual(pieces[1]["points"], [(0.0, 0.0, 0.0), (1.0, 1.0, 0.0), (0.0, 1.0, 0.0)])
            with open(path, "w") as file:
                file.write("v 0 0 0\nf 1 2 3\n")
            with self.assertRaises(job.Problem):
                obj.read_clothes(path)
        finally:
            shutil.rmtree(folder)

    def test_undress_leaves_the_persons_own_parts_and_extensions_as_they_were(self):
        model = glb.Model(*_parts(character(extra_unused=True)))
        doc = model.doc
        doc["materials"].append({"name": "skin_alt"})
        doc["extensionsUsed"] = ["KHR_materials_variants"]
        doc["extensions"] = {"KHR_materials_variants": {"variants": [{"name": "pale"}]}}
        doc["meshes"][0]["primitives"][0]["extensions"] = {
            "KHR_materials_variants": {"mappings": [{"material": 1, "variants": [0]}]}}
        doc["animations"] = [{"samplers": [{"input": 0, "output": 0}],
                              "channels": [{"sampler": 0, "target": {"node": 2, "path": "translation"}}]}]
        before = json.dumps(doc, sort_keys=True)
        size = len(model.bin)
        glb.dress(model, [GARMENT], 0)
        dressed = glb.Model(*_parts(glb.save_bytes(model)))
        self.assertEqual(len(dressed.list("materials")), 3)
        glb.undress(dressed)
        self.assertEqual(dressed.doc["asset"].pop("generator"), "Cashel Bridge for Marvelous Designer")
        dressed.doc["asset"]["generator"] = "test"
        self.assertEqual(json.dumps(dressed.doc, sort_keys=True), before)
        self.assertEqual(len(dressed.bin), size)

    def test_undress_refuses_clothes_moved_away_from_the_end(self):
        model = glb.Model(*_parts(character()))
        glb.dress(model, [GARMENT], 0)
        model.doc["materials"].append({"name": "added later"})
        with self.assertRaises(job.Problem) as caught:
            glb.undress(model)
        self.assertIn("changed outside the bridge", str(caught.exception))

    def test_rigid_part_under_a_bone_passes_that_bone_on(self):
        model = glb.Model(*_parts(character()))
        doc = model.doc
        primitive = doc["meshes"][0]["primitives"][0]
        doc["meshes"].append({"name": "hat", "primitives": [{"attributes": {"POSITION": primitive["attributes"]["POSITION"]},
                                                              "indices": primitive["indices"]}]})
        doc["nodes"].append({"name": "hat", "mesh": 1, "translation": [0, 3, 0]})
        doc["nodes"][2]["children"] = [4]
        body = glb.body(model)
        self.assertEqual(len(body.points), 32)
        self.assertEqual(body.influences[16:], [[(1, 1.0)]] * 16)

    def test_obj_numbers_must_be_finite(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "clothes.obj")
            with open(path, "w") as file:
                file.write("v nan 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
            with self.assertRaises(job.Problem):
                obj.read_clothes(path)

    def test_job_module_is_free_of_marvelous(self):
        # The helpers import nothing from Marvelous Designer, so the tests can run them.
        for name in ("cashel_job", "cashel_glb", "cashel_obj", "cashel_fit", "cashel_marvelous"):
            text = (HELPERS / (name + ".py")).read_text()
            for module in ("import_api", "export_api", "utility_api", "fabric_api", "pattern_api", "ApiTypes"):
                self.assertNotIn("import " + module, text)
        importlib.reload(md_side)


def _sorted(points):
    return sorted(points, key=lambda p: tuple(round(v, 4) for v in p))


def _parts(data):
    """A GLB's JSON and binary chunk, read with no checks."""
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    at = 20 + length
    binary = data[at + 8:] if at < len(data) else b""
    return doc, binary


def _lifted(height):
    """The test character standing on a step: every node moved up."""
    model = glb.Model(*_parts(character()))
    model.doc["nodes"][0]["translation"] = [0, height, 0]
    model.doc["nodes"][3]["translation"] = [0, height, 0]
    # A skinned mesh's own node doesn't move it: its bones, under the root, do.
    return glb.save_bytes(model)


if __name__ == "__main__":
    unittest.main()
