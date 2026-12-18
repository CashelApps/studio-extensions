"""An in-memory stand-in for Marvelous Designer's Python API, for the bridge's tests.

It keeps a scene of one avatar and some pattern pieces, each a small
sheet of triangles, and answers the few script functions the bridge
calls the way Marvelous Designer's documentation says they answer. Like
the real program it works in millimetres, and it can be told to set an
imported avatar on the ground or change its unit, so the tests can check
the bridge puts the clothes back where the body was.
"""

import json
import math
import os


class Options:
    """ApiTypes.ImportExportOption and ImportZPRJOption: plain fields."""

    def __init__(self):
        self.ImportObjectType = 0
        self.scale = 1.0
        self.bAutoTranslate = True
        self.axisX, self.axisY, self.axisZ = 0, 1, 2
        self.bInvertX = self.bInvertY = self.bInvertZ = False
        self.bExportGarment = True
        self.bExportAvatar = True
        self.bSingleObject = True
        self.weldType = 0
        self.bThin = False
        self.bSaveInZip = False
        self.bAppend = False
        self.bLoadGarment = True
        self.bLoadAvatar = True


class Scene:
    def __init__(self):
        self.avatar = []  # points in millimetres
        self.avatar_faces = []
        self.pieces = []  # {"name", "points", "faces", "fabric"}
        self.fabrics = [{"name": "Default", "colour": [0.8, 0.8, 0.8, 1.0], "file": None}]

    def to_json(self):
        return {"avatar": self.avatar, "avatar_faces": self.avatar_faces,
                "pieces": self.pieces, "fabrics": self.fabrics}

    @classmethod
    def from_json(cls, data):
        scene = cls()
        scene.avatar = [tuple(p) for p in data["avatar"]]
        scene.avatar_faces = [tuple(f) for f in data["avatar_faces"]]
        scene.pieces = data["pieces"]
        scene.fabrics = data["fabrics"]
        return scene


class Marvelous:
    """The modules the bridge reaches: ApiTypes, import_api, export_api and the rest."""

    def __init__(self, major=2026, ground=False, unit=1.0, squash=1.0):
        self.major = major
        self.ground = ground  # set an imported avatar on the ground, as auto translate does
        self.unit = unit  # multiply an imported avatar by this, as a wrong unit would
        self.squash = squash  # squash an imported avatar's height, as a person editing it might
        self.scene = Scene()
        self.calls = []
        self.messages = []
        self.ApiTypes = self
        self.import_api = self
        self.export_api = self
        self.utility_api = self
        self.pattern_api = self
        self.fabric_api = self
        self.fail_export = False
        self.fail_save = False  # ExportZPrj answers "" and saves nothing
        self.bare = False  # ExportOBJ writes clothes with no UVs or normals

    # ApiTypes
    def ImportExportOption(self):
        return Options()

    def ImportZPRJOption(self):
        return Options()

    # utility_api
    def GetMajorVersion(self):
        return self.major

    def NewProject(self):
        self.calls.append("NewProject")
        self.scene = Scene()

    def DisplayMessageBox(self, words):
        self.messages.append(words)

    def SetSimulationQuality(self, quality, mode):
        self.calls.append(("SetSimulationQuality", quality, mode))

    def Simulate(self, steps):
        self.calls.append(("Simulate", steps))
        # Clothes settle: each step pulls them 0.01 mm down.
        for piece in self.scene.pieces:
            piece["points"] = [(x, y - 0.01 * steps, z) for x, y, z in piece["points"]]
        return True

    # import_api
    def ImportOBJ(self, path, option):
        self.calls.append(("ImportOBJ", option.ImportObjectType, option.bAutoTranslate))
        points, faces = [], []
        with open(path, encoding="utf-8") as file:
            for line in file:
                parts = line.split()
                if parts and parts[0] == "v":
                    points.append(tuple(float(v) * option.scale * self.unit for v in parts[1:4]))
                elif parts and parts[0] == "f":
                    faces.append(tuple(int(v.split("/")[0]) - 1 for v in parts[1:]))
        if not points:
            return False
        if self.squash != 1.0:
            points = [(x, y * self.squash, z) for x, y, z in points]
        if self.ground or option.bAutoTranslate:
            low = min(p[1] for p in points)
            points = [(x, y - low, z) for x, y, z in points]
        self.scene.avatar, self.scene.avatar_faces = points, faces
        return True

    def ImportZprj(self, path, option):
        self.calls.append(("ImportZprj", option.bAppend))
        with open(path, encoding="utf-8") as file:
            self.scene = Scene.from_json(json.load(file))
        return True

    # export_api
    def ExportZPrj(self, path, thumbnail=True):
        self.calls.append("ExportZPrj")
        if self.fail_save:
            return ""
        with open(path, "w", encoding="utf-8") as file:
            json.dump(self.scene.to_json(), file)
        return path

    def ExportOBJ(self, path, option):
        self.calls.append(("ExportOBJ", option.bExportGarment, option.bExportAvatar))
        if self.fail_export:
            return []
        folder = os.path.dirname(path)
        mtl = os.path.splitext(path)[0] + ".mtl"
        lines = ["mtllib " + os.path.basename(mtl)]
        base = 1
        uv = 1
        materials = []
        if option.bExportAvatar:
            lines.append("o Avatar")
            lines += ["v %f %f %f" % p for p in self.scene.avatar]
            lines += ["f " + " ".join(str(base + i) for i in face) for face in self.scene.avatar_faces]
            base += len(self.scene.avatar)
        if option.bExportGarment:
            for piece in self.scene.pieces:
                fabric = self.scene.fabrics[piece["fabric"]]
                name = "%s_FRONT_%d" % (fabric["name"].replace(" ", "_"), piece["fabric"])
                if name not in [m[0] for m in materials]:
                    materials.append((name, fabric))
                lines.append("o " + piece["name"])
                lines.append("usemtl " + name)
                lines += ["v %f %f %f" % tuple(p) for p in piece["points"]]
                if self.bare:  # points only, as an OBJ with no UVs or normals has
                    for face in piece["faces"]:
                        lines.append("f " + " ".join(str(base + i) for i in face))
                    base += len(piece["points"])
                    continue
                lines += ["vt %f %f" % (n / max(len(piece["points"]) - 1, 1), 0.5) for n in range(len(piece["points"]))]
                lines += ["vn 0 0 1" for _ in piece["points"]]
                for face in piece["faces"]:
                    lines.append("f " + " ".join("%d/%d/%d" % (base + i, uv + i, base + i) for i in face))
                base += len(piece["points"])
                uv += len(piece["points"])
        with open(path, "w", encoding="utf-8") as file:
            file.write("\n".join(lines) + "\n")
        with open(mtl, "w", encoding="utf-8") as file:
            for name, fabric in materials:
                file.write("newmtl %s\nKd %f %f %f\nd %f\n" % (name, *fabric["colour"]))
                if fabric.get("picture"):
                    file.write("map_Kd %s\n" % fabric["picture"])
                    with open(os.path.join(folder, fabric["picture"]), "wb") as picture:
                        picture.write(b"\x89PNG\r\n\x1a\nstand-in")
        return [path, mtl]

    # pattern_api
    def GetPatternCount(self):
        return len(self.scene.pieces)

    def GetPatternPieceName(self, index):
        return self.scene.pieces[index]["name"]

    # fabric_api
    def AddFabric(self, path):
        name = os.path.splitext(os.path.basename(path))[0]
        fabric = {"name": name, "colour": [0.5, 0.5, 0.5, 1.0], "file": path}
        with open(path, "rb") as file:
            start = file.read(1)
        if start == b"{":  # a fabric this stand-in saved with ExportFabric
            with open(path, encoding="utf-8") as file:
                fabric = json.load(file)
        self.scene.fabrics.append(fabric)
        return len(self.scene.fabrics) - 1

    def ExportFabric(self, path, index):
        with open(path, "w", encoding="utf-8") as file:
            json.dump(dict(self.scene.fabrics[index]), file)
        return path

    def AssignFabricToPattern(self, fabric, pattern, option):
        if option != 1 or not 0 <= fabric < len(self.scene.fabrics):
            return False
        self.scene.pieces[pattern]["fabric"] = fabric
        return True

    def GetFabricIndexForPattern(self, pattern):
        return self.scene.pieces[pattern]["fabric"]

    def SetFabricPBRMaterialBaseColor(self, fabric, face, r, g, b, a):
        self.calls.append(("SetFabricPBRMaterialBaseColor", fabric, face))
        if face == 0:
            self.scene.fabrics[fabric]["colour"] = [r, g, b, a]
        return True

    # What a person does by hand in the window.
    def sew_shirt(self, picture=False):
        """Two pieces wrapped round the upper half of the avatar, a little off its surface."""
        low = [min(p[n] for p in self.scene.avatar) for n in range(3)]
        high = [max(p[n] for p in self.scene.avatar) for n in range(3)]
        mid_y = (low[1] + high[1]) / 2
        cx, cz = (low[0] + high[0]) / 2, (low[2] + high[2]) / 2
        rx, rz = (high[0] - low[0]) / 2 * 1.05, (high[2] - low[2]) / 2 * 1.05
        if picture:
            self.scene.fabrics[0]["picture"] = "cotton.png"
        for name, start in (("Front", 0.0), ("Back", math.pi)):
            points, faces = [], []
            rows, columns = 4, 6
            for r in range(rows):
                y = mid_y + (high[1] - mid_y) * (0.1 + 0.8 * r / (rows - 1))
                for c in range(columns):
                    angle = start + math.pi * c / (columns - 1)
                    points.append((cx + rx * math.cos(angle), y, cz + rz * math.sin(angle)))
            for r in range(rows - 1):
                for c in range(columns - 1):
                    a = r * columns + c
                    faces.append((a, a + 1, a + columns + 1, a + columns))
            self.scene.pieces.append({"name": name, "points": points, "faces": faces, "fabric": 0})
