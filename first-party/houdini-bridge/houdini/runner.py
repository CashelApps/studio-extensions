"""One Studio model, one locally approved SOP asset, one hython process."""

import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import sys
import tempfile


INVALID = "The model job is incomplete. Start it again from Studio."
APPROVAL = "Choose a reviewed HDA and its matching SHA-256 file in your Cashel Houdini folder."
GLB = "Use a self-contained static GLB with embedded buffers and images, up to 128 MiB."
LICENCE = "Use a commercial or eligible Indie licence for hython and GLB export."
FILENAME = re.compile(r"[A-Za-z0-9_-]{1,48}\.hda(?:lc)?")
RESERVED = re.compile(r"con|prn|aux|nul|com\d|lpt\d", re.I)


class Problem(Exception):
    """Only these messages are safe to return to the caller."""


def require(ok, message=INVALID):
    if not ok:
        raise Problem(message)


def checked(path):
    require(path.resolve() == path)
    return path


def file_size(path, limit, error):
    require(checked(path).is_file(), error)
    size = path.stat().st_size
    require(0 < size <= limit, error)
    return size


def job_folder(path):
    folder = Path(path)
    require(folder.is_absolute() and folder.is_dir())
    folder = folder.resolve()
    require(folder.parent.name == "jobs" and re.fullmatch("[a-f0-9]{24}", folder.name))
    require(Path(os.environ["CASHEL_BRIDGE_JOB"]).resolve() == folder)
    return folder


def read_job(folder):
    # Houdini expands variables, frame numbers and expressions in file parameters.
    require(not any(c in str(folder) for c in "$#`"),
            "Move the Studio folder to a path without dollar signs, number signs or backticks.")
    source = folder / "job.json"
    file_size(source, 512 * 1024, INVALID)
    job = json.loads(source.read_bytes())
    require(type(job.get("layout")) is int and job["layout"] == 1 and job["job"] == folder.name)
    require(job["plugin"] == "cashel.houdini-bridge" and job["way"] == "job")
    inspect = job["tool"] == "inspect_hda"
    require(inspect or job["tool"] == "run_hda")
    require(isinstance(job["objects"], list) and len(job["objects"]) == 1,
            "Pick one model for the Houdini job.")
    model = job["objects"][0]
    asset = model["asset"]
    require(re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", asset) and not RESERVED.fullmatch(asset))
    require(model["kind"] == "model" and model["link"] == job["game"] + "/" + asset)
    require(model["file"] == f"out/{asset}.glb" and model["back"] == f"back/{asset}.glb")
    require(checked(folder / model["file"]).is_file())
    require(checked(folder / "back").is_dir() and not any((folder / "back").iterdir()))
    args = job["arguments"]
    allowed = {"page"} if inspect else {"settings", "use_input"}
    require(isinstance(args, dict) and set(args) <= allowed | {"asset", "hda"})
    require(args.get("asset", asset) == asset)
    return inspect, args, model


def embedded(pairs):
    # Reject ambiguous keys before two different GLB readers interpret them.
    data = dict(pairs)
    require(len(data) == len(pairs) and "uri" not in data, GLB)
    return data


def check_glb(path):
    size = file_size(path, 128 * 1024 * 1024, GLB)
    with path.open("rb") as stream:
        magic, version, total, length, kind = struct.unpack("<4sIII4s", stream.read(20))
        require((magic, version, total, kind) == (b"glTF", 2, size, b"JSON"), GLB)
        require(0 < length <= min(size - 28, 16 * 1024 * 1024) and length % 4 == 0, GLB)
        doc = json.loads(stream.read(length), object_pairs_hook=embedded)
        count, chunk = struct.unpack("<I4s", stream.read(8))
        require(chunk == b"BIN\0" and count > 0 and count + length + 28 == size, GLB)
    require(doc["asset"]["version"] == "2.0" and doc.get("meshes"), GLB)
    require(not doc.get("animations") and not doc.get("skins"), GLB)
    require(len(doc["buffers"]) == 1 and count - 3 <= doc["buffers"][0]["byteLength"] <= count, GLB)
    require(all("bufferView" in image for image in doc.get("images", [])), GLB)
    require(all(mesh["primitives"] and all(not part.get("targets") for part in mesh["primitives"])
                for mesh in doc["meshes"]), GLB)


def approved_files():
    shelf = checked(Path.home().resolve() / "Cashel Houdini")
    require(shelf.is_dir(), APPROVAL)
    files = {}
    for path in shelf.iterdir():
        if FILENAME.fullmatch(path.name) and not RESERVED.fullmatch(path.stem):
            digest = path.with_suffix(path.suffix + ".sha256")
            if checked(path).is_file() and checked(digest).is_file():
                files[path.name] = (path, digest)
                require(len(files) <= 24, "Keep at most 24 approved Houdini files in this folder.")
    require(files, APPROVAL)
    return files


def snapshot(folder, path, digest):
    """Only the verified copy goes to Houdini, never the mutable library file."""
    file_size(digest, 256, APPROVAL)
    with digest.open("rb") as file:
        words = file.read(257).split()
    require(words and re.fullmatch(b"[0-9a-fA-F]{64}", words[0]), APPROVAL)
    expected = words[0].decode("ascii").lower()
    size = file_size(path, 128 * 1024 * 1024, APPROVAL)
    copy = folder / ("generator" + path.suffix)
    checksum = hashlib.sha256()
    with path.open("rb") as source, copy.open("xb") as target:
        while size:
            block = source.read(min(size, 1024 * 1024))
            require(block, APPROVAL)
            size -= len(block)
            checksum.update(block)
            target.write(block)
        require(not source.read(1) and checksum.hexdigest() == expected, APPROVAL)
    return copy


def check_licence(hou, suffix):
    categories = hou.licenseCategoryType
    actual = hou.licenseCategory()
    require(actual == categories.Indie or
            (actual == categories.Commercial and suffix == ".hda"), LICENCE)


def generator(hou, library, source, requested):
    require(hou.applicationVersion()[:2] >= (20, 5), "Choose Houdini 20.5 or newer.")
    check_licence(hou, library.suffix)
    hou.hda.installFile(library.as_posix(), change_oplibraries_file=False, force_use_assets=True)
    check_licence(hou, library.suffix)
    category = hou.sopNodeTypeCategory()
    definitions = [d for d in hou.hda.definitionsInFile(library.as_posix())
                   if d.nodeTypeCategory() == category]
    require(len(definitions) == 1, "Use a library with a single SOP definition.")
    name = definitions[0].nodeTypeName()
    kind = hou.nodeType(category, name)
    require(kind and kind.definition() and Path(kind.definition().libraryFilePath()).resolve() == library,
            "Houdini selected a different definition. Check the asset's name and version.")
    low, high = kind.minNumInputs(), kind.maxNumInputs()
    require(low <= 1, "This generator needs more than one input. Choose a generator with at most one required input.")
    feed = requested.get("use_input", low == 1)
    require(type(feed) is bool and low <= int(feed) <= high, "Check the generator's geometry input requirement.")
    geo = hou.node("/obj").createNode("geo", run_init_scripts=False)
    node = geo.createNode(name, exact_type_name=True)
    if feed:
        reader = geo.createNode("gltf")
        reader.parm("gltffile").set(source.as_posix())
        reader.parm("importnodegeometryas").set(1)  # Flatten packed scene nodes.
        reader.cook(force=True)
        require(not reader.errors() and reader.geometry().primCount() > 0,
                "Houdini could not load the model as geometry.")
        node.setInput(0, reader)
    return node, ("required" if low else "optional" if high else "none")


def control(hou, parm):
    """A plain value converter and a short description, or no writable control."""
    t = parm.parmTemplate()
    kinds = hou.parmTemplateType
    kind = t.type()
    if (kind not in (kinds.Float, kinds.Int, kinds.Menu, kinds.Toggle, kinds.String)
            or not re.fullmatch("[a-zA-Z_][a-zA-Z0-9_]{0,62}", parm.name())
            or t.numComponents() != 1 or t.isHidden() or parm.isHidden() or parm.isDisabled()
            or parm.isLocked() or parm.isMultiParmInstance() or parm.keyframes()
            or t.scriptCallback()):
        return None
    if kind == kinds.Toggle:
        return "true/false", lambda v: int(v) if type(v) is bool else None
    if kind in (kinds.Menu, kinds.String, kinds.Int):
        if t.itemGeneratorScript():
            return None
        items = t.menuItems()
        if items:
            if kind == kinds.String and t.stringType() != hou.stringParmType.Regular:
                return None
            if len(items) > 24 or not all(re.fullmatch(r"[a-zA-Z0-9_-]{1,40}", k) for k in items):
                return None

            # Houdini accepts the internal token even for an integer menu.
            return "one of " + ", ".join(items), lambda v: v if v in items else None
        if kind != kinds.Int:
            return None
    lo, hi = t.minValue(), t.maxValue()

    def numeric(v):
        if type(v) in (float, int) and lo <= v <= hi and math.isfinite(v):
            if kind == kinds.Float:
                return float(v)
            if int(v) == v:
                return int(v)
        return None

    label = "number" if kind == kinds.Float else "integer"
    return f"{label} from {lo} to {hi}", numeric


def controls(hou, node):
    node.updateParmStates()
    found = {}
    for parm in node.parms():
        spec = control(hou, parm)
        if spec is not None:
            found[parm.name()] = (parm, *spec)
    return found


def describe(name, feed, options, page):
    pages = [""]
    for key, (_, label, _) in options.items():
        line = f"\n{key} = {label}"
        if len(pages[-1]) + len(line) > 1700:
            pages.append("")
        pages[-1] += line
    require(type(page) is int and 1 <= page <= len(pages),
            f"Choose a page from 1 to {len(pages)}.")
    detail = pages[page - 1] or " No editable controls."
    return f"{name}, geometry input {feed}. Controls, page {page} of {len(pages)}.{detail}"


def run(hou, folder):
    inspect, args, model = read_job(folder)
    files = approved_files()
    if "hda" not in args and len(files) > 1:
        require(inspect, "Choose one approved generator by name with inspect_hda.")
        return "Choose a generator with hda. Available files " + ", ".join(sorted(files))
    name = args.get("hda", next(iter(files)))
    require(isinstance(name, str) and name in files, APPROVAL)
    check_glb(folder / model["file"])
    library = snapshot(folder, *files[name])
    node, feed = generator(hou, library, folder / model["file"], args)
    options = controls(hou, node)
    if inspect:
        return describe(name, feed, options, args.get("page", 1))

    settings = args.get("settings", {})
    require(isinstance(settings, dict) and len(settings) <= 64, "Set at most 64 Houdini controls.")
    updates = []
    for key, value in settings.items():
        require(key in options, "Unknown or unavailable control. Check inspect_hda.")
        parm, _, convert = options[key]
        converted = convert(value)
        require(converted is not None, f"Check the value for {key} with inspect_hda.")
        updates.append((parm, converted))
    for parm, value in updates:
        parm.set(value, follow_parm_reference=False)
    node.updateParmStates()
    require(all(not parm.isHidden() and not parm.isDisabled() for parm, _ in updates),
            "One setting hides or disables another. Remove the conflicting control.")
    node.cook(force=True)
    require(not node.errors() and node.geometry().primCount() > 0,
            "The generator produced no usable geometry. Check its inputs and controls.")
    output = folder / "result.glb"
    require(not output.exists() and not output.is_symlink())
    writer = node.parent().createNode("rop_gltf")
    writer.setInput(0, node)
    writer.parm("outputfile").set(output.as_posix())
    writer.parm("execute").pressButton()
    require(not writer.errors(), "Houdini could not export the generated mesh.")
    check_licence(hou, library.suffix)
    check_glb(output)
    os.replace(output, checked(folder / model["back"]))
    return f"Generated a static mesh with {name} and {len(settings)} supplied controls."


def main():
    try:
        folder = job_folder(sys.argv[1])
    except Exception:
        return 1
    try:
        import hou
        response = {"says": run(hou, folder)}
    except Problem as error:
        response = {"problem": str(error)}
    except Exception:
        response = {"problem": "Check the Houdini licence, the approved asset and the GLB export in Houdini."}
    with tempfile.NamedTemporaryFile("w", dir=folder, delete=False) as report:
        json.dump(response, report)
    os.replace(report.name, folder / "said.json")
    return int("problem" in response)


if __name__ == "__main__":
    sys.exit(main())
