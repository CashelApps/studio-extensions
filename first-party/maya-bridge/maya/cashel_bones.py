# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Match a character's bones to the names of Cashel's standard skeleton.

Cashel's standard skeleton uses the humanoid bone names of VRM 1.0, an
open standard: hips, spine, chest, upperChest, neck, head, leftUpperArm and
so on. Rigs name their bones in many ways (Mixamo's LeftForeArm, Unreal's
lowerarm_l, Character Creator's CC_Base_L_Forearm, VRoid's
J_Bip_L_LowerArm), so this reads the shape of the skeleton first and the
words in the names second:

- the head, hands and feet are found by their words;
- the hips are where the head's and the feet's chains meet;
- each limb is read along its chain, so the bone two above the hand is the
  upper arm whatever it is called, and twist and roll helpers are skipped;
- the spine is split at the bone the arms hang from;
- left and right come from the name, or from which side of the body the
  bone is on when the name doesn't say.

Written from scratch by Cashel. It needs no Maya, so the tests run it on
its own.
"""

import re

import cashel_maths as maths
from cashel_job import Problem

FINGERS = ("thumb", "index", "middle", "ring", "little")
FINGER_WORDS = {"thumb": ("thumb",), "index": ("index", "pointer"), "middle": ("middle", "mid"),
                "ring": ("ring",), "little": ("pinky", "pinkie", "little", "small")}
SPINE = ("spine", "chest", "upperChest")
LIMBS = {"Arm": ("Shoulder", "UpperArm", "LowerArm", "Hand"), "Leg": ("UpperLeg", "LowerLeg", "Foot")}
NEEDED = ("hips", "spine", "head", "leftUpperArm", "leftLowerArm", "leftHand", "rightUpperArm",
          "rightLowerArm", "rightHand", "leftUpperLeg", "leftLowerLeg", "leftFoot", "rightUpperLeg",
          "rightLowerLeg", "rightFoot")
STANDARD = set(NEEDED) | {"chest", "upperChest", "neck", "jaw", "leftEye", "rightEye", "leftShoulder",
                          "rightShoulder", "leftToes", "rightToes"}
for _side in ("left", "right"):
    STANDARD.add(f"{_side}ThumbMetacarpal")
    STANDARD.add(f"{_side}ThumbProximal")
    STANDARD.add(f"{_side}ThumbDistal")
    for _finger in FINGERS[1:]:
        for _part in ("Proximal", "Intermediate", "Distal"):
            STANDARD.add(f"{_side}{_finger.title()}{_part}")
# Names other tools put before every bone, which say nothing about it.
# Each needs a separator after it, so Right or Bone-less names are left whole.
PREFIXES = re.compile(r"^(?:mixamorig\d*|cc_base|j_bip|j_sec|bip\d*|bone|def|org|mch|armature|"
                      r"skeleton|rig|jnt|joint)[_.\-: ]+", re.I)
SKIP = {"twist", "roll", "end", "nub", "tip", "top", "share", "helper", "ik", "pole", "target", "ctrl",
        "control", "socket", "prop", "weapon", "attach"}
UNCHANGED = ("Nothing was renamed: the bones already have Cashel's names.")


class Bones:
    """The skeleton of a scene: the bones of its skins, with their families."""

    def __init__(self, scene):
        self.scene = scene
        nodes = scene["nodes"]
        self.bones = sorted({j for skin in scene["skins"] for j in skin["joints"]})
        if not self.bones:
            raise Problem("This model has no skeleton, so there are no bones to rename.")
        self.names = {b: nodes[b]["name"] for b in self.bones}
        self.parent = {b: nodes[b]["parent"] for b in self.bones}
        self.children = {b: [] for b in self.bones}
        for n, node in enumerate(nodes):
            if n in self.children and node["parent"] in self.children:
                self.children[node["parent"]].append(n)
        world = []
        for node in nodes:
            local = maths.compose(node["t"], node["r"], node["s"])
            world.append(local if node["parent"] is None else maths.multiply(local, world[node["parent"]]))
        self.where = {b: (world[b][12], world[b][13], world[b][14]) for b in self.bones}
        self.words = {b: words(self.names[b]) for b in self.bones}

    def depth(self, bone):
        count = 0
        while self.parent.get(bone) in self.children:
            bone = self.parent[bone]
            count += 1
        return count

    def above(self, bone):
        """The bone, then each bone above it, up to the skeleton's top."""
        out = []
        while bone in self.children:
            out.append(bone)
            bone = self.parent[bone]
        return out

    def meet(self, bones):
        """The lowest bone above, or equal to, every bone given."""
        chains = [self.above(b) for b in bones]
        shared = set(chains[0]).intersection(*chains[1:])
        for bone in chains[0]:
            if bone in shared:
                return bone
        return None

    def path(self, top, bone):
        """The bones from just below top down to bone."""
        chain = self.above(bone)
        if top not in chain:
            return []
        return list(reversed(chain[:chain.index(top)]))

    def helper(self, bone):
        return bool(SKIP & set(self.words[bone]["tokens"]))

    def side(self, bone):
        said = self.words[bone]["side"]
        if said:
            return said
        x = self.where[bone][0]
        # glTF characters face +Z, so their left hand is on the +X side.
        return "left" if x > 1e-6 else "right" if x < -1e-6 else None

    def having(self, test):
        return sorted((b for b in self.bones if not self.helper(b) and test(self.words[b])),
                      key=lambda b: (self.depth(b), b))


def words(name):
    """The plain words of a bone name, and the side it says, if any."""
    name = name.rsplit(":", 1)[-1].rsplit("|", 1)[-1]
    while True:
        stripped = PREFIXES.sub("", name, count=1)
        if stripped == name or not stripped:
            break
        name = stripped
    tokens = []
    for part in re.split(r"[^A-Za-z0-9]+", name):
        tokens.extend(t.lower() for t in re.findall(r"[A-Z]+(?![a-z])|[A-Z]?[a-z]+|\d+", part))
    side = None
    kept = []
    for token in tokens:
        if token in ("l", "left", "lf", "lft") and side in (None, "left"):
            side = "left"
        elif token in ("r", "right", "rt", "rgt") and side in (None, "right"):
            side = "right"
        else:
            kept.append(token)
    numbers = [int(t) for t in kept if t.isdigit()]
    return {"tokens": kept, "text": "".join(t for t in kept if not t.isdigit()), "side": side,
            "number": numbers[-1] if numbers else None}


def finger_of(info):
    for finger, names in FINGER_WORDS.items():
        if any(name in info["text"] for name in names):
            return finger
    return None


def is_hand(info):
    return (("hand" in info["text"] or "wrist" in info["text"]) and finger_of(info) is None
            and "end" not in info["tokens"])


def is_foot(info):
    return ("foot" in info["text"] or "ankle" in info["text"]) and "toe" not in info["text"]


def is_head(info):
    return "head" in info["text"] and not {"top", "end", "nub"} & set(info["tokens"])


def match(scene, used=None):
    """The standard name of each bone that has one: a map of node to name.

    used, when given, is the set of bones that move a vertex. A bone at the
    tip of a finger that moves none is the finger's end, not its last bone.
    """
    skeleton = Bones(scene)
    out = {}

    def give(bone, name):
        if bone is not None and name not in out.values() and bone not in out:
            out[bone] = name

    heads = skeleton.having(is_head)
    hands = {"left": None, "right": None}
    feet = {"left": None, "right": None}
    for bone in skeleton.having(is_hand):
        side = skeleton.side(bone)
        if side and hands[side] is None:
            hands[side] = bone
    for bone in skeleton.having(is_foot):
        side = skeleton.side(bone)
        if side and feet[side] is None:
            feet[side] = bone
    missing = [part for part, found in (("a head", heads), ("a left hand", hands["left"]),
                                        ("a right hand", hands["right"]), ("a left foot", feet["left"]),
                                        ("a right foot", feet["right"])) if not found]
    if missing:
        raise Problem("The bridge couldn't find " + ", ".join(missing) + " in this skeleton by its bone names. "
                      "Give the names yourself with the names setting, from each bone to a Cashel name.")
    head = heads[0]
    hips = skeleton.meet([head, feet["left"], feet["right"]])
    if hips is None:
        raise Problem("The head and feet aren't in one skeleton, so the bridge can't tell where the hips are.")
    give(hips, "hips")

    # The spine, from the hips to the head, split where the arms hang.
    trunk = skeleton.path(hips, head)[:-1]
    shoulders = skeleton.meet([hands["left"], hands["right"]])
    necks = [i for i, b in enumerate(trunk) if "neck" in skeleton.words[b]["text"]]
    split = trunk.index(shoulders) + 1 if shoulders in trunk else necks[0] if necks else len(trunk)
    spine = [b for b in trunk[:split] if not skeleton.helper(b)]
    if len(spine) >= 3:
        names = [(spine[0], "spine"), (spine[-2], "chest"), (spine[-1], "upperChest")]
    else:
        names = list(zip(spine, SPINE))
    for bone, name in names:
        give(bone, name)
    neck = trunk[necks[0]] if necks and necks[0] >= split else trunk[split] if split < len(trunk) else None
    give(neck, "neck")
    give(head, "head")
    for bone in skeleton.children[head]:
        info = skeleton.words[bone]
        if "jaw" in info["text"]:
            give(bone, "jaw")
        elif "eye" in info["text"] and skeleton.side(bone):
            give(bone, skeleton.side(bone) + "Eye")

    for side in ("left", "right"):
        top = shoulders if shoulders in skeleton.children else hips
        arm = [b for b in skeleton.path(top, hands[side]) if not skeleton.helper(b)]
        parts = LIMBS["Arm"]
        for bone, part in zip(reversed(arm), reversed(parts)):
            give(bone, side + part)
        leg = [b for b in skeleton.path(hips, feet[side]) if not skeleton.helper(b)]
        for bone, part in zip(reversed(leg), reversed(LIMBS["Leg"])):
            give(bone, side + part)
        foot = feet[side]
        toes = [b for b in skeleton.children[foot] if not skeleton.helper(b)]
        worded = [b for b in toes if "toe" in skeleton.words[b]["text"] or "ball" in skeleton.words[b]["text"]]
        if worded or len(toes) == 1:
            give((worded or toes)[0], side + "Toes")
        fingers(skeleton, hands[side], side, used, give)
    for name in NEEDED:
        if name not in out.values():
            raise Problem(f"The bridge couldn't find the {spoken(name)} in this skeleton. "
                          "Give the names yourself with the names setting, from each bone to a Cashel name.")
    return out


def spoken(name):
    return re.sub(r"(?<=[a-z])(?=[A-Z])", " ", name).lower()


def fingers(skeleton, hand, side, used, give):
    """Name each finger's bones, from the hand down each chain."""
    for start in skeleton.children[hand]:
        chain, bone = [], start
        while bone is not None:
            if not skeleton.helper(bone):
                chain.append(bone)
            below = [c for c in skeleton.children[bone] if not skeleton.helper(c)]
            bone = below[0] if len(below) == 1 else None
        finger = next((finger_of(skeleton.words[b]) for b in chain if finger_of(skeleton.words[b])), None)
        if finger is None or not chain:
            continue
        leaf = chain[-1]
        if len(chain) > 3 and not skeleton.children[leaf] and (
                (used is not None and leaf not in used)
                or (skeleton.words[leaf]["number"] or 0) > len(chain) - 1 >= 3):
            chain = chain[:-1]
        if finger == "thumb":
            parts = ("Metacarpal", "Proximal", "Distal")
        else:
            parts = ("Proximal", "Intermediate", "Distal")
        for bone, part in zip(reversed(chain), reversed(parts)):
            give(bone, f"{side}{finger.title()}{part}")


def given(scene, names):
    """The person's own map from bone names to standard names, checked."""
    if not isinstance(names, dict) or not names or len(names) > 256:
        raise Problem("Give names as a map from each bone's name to a Cashel bone name.")
    by_name = {}
    for b in {j for skin in scene["skins"] for j in skin["joints"]}:
        by_name.setdefault(scene["nodes"][b]["name"], []).append(b)
    out = {}
    for old, new in names.items():
        if not isinstance(new, str) or new not in STANDARD:
            raise Problem(f"{str(new)[:40]} isn't one of Cashel's bone names. Use names like hips, spine, "
                          "leftUpperArm or rightIndexProximal.")
        found = by_name.get(old, [])
        if len(found) != 1:
            raise Problem(f"The skeleton has {'no' if not found else 'more than one'} bone called {str(old)[:40]}.")
        if new in out.values():
            raise Problem(f"Give {new} to one bone only.")
        out[found[0]] = new
    return out


def rename(scene, mapping):
    """Give the bones their new names and keep every other node's name free of them.

    Returns how many bones changed name.
    """
    nodes = scene["nodes"]
    changed = 0
    taken = set(mapping.values())
    for n, node in enumerate(nodes):
        if n in mapping:
            if node["name"] != mapping[n]:
                node["name"] = mapping[n]
                changed += 1
        elif node["name"] in taken:
            node["name"] = f"{node['name']}_old"
    return changed
