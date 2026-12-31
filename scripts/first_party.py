"""Check Cashel's editable plugin sources and generate directory skill copies."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
from zipfile import ZipFile

from catalog import MAX_BYTES, ROOT, data, name, require, skill, unique
from releases import inspect_pack

EXTENSIONS = {".json", ".txt", ".md", ".lua", ".luau", ".py", ".glsl", ".js"}
EXPECTED = {"aseprite-bridge", "audacity-bridge", "behaviour-trees", "blender-bridge", "camera-kit",
            "dialogue-quests", "figma-bridge", "fmod-bridge", "gimp-bridge",
            "houdini-bridge", "krita-bridge", "ldtk-bridge", "magicavoxel-bridge",
            "marvelous-designer-bridge", "maya-bridge", "photoshop-bridge",
            "project-health", "reaper-bridge", "river-tools", "spine-bridge",
            "substance-designer-bridge", "substance-painter-bridge", "tiled-bridge",
            "toon-looks", "wwise-bridge", "zbrush-bridge"}
# Plugins whose scripts call an app's own library are under a licence that fits it, and
# the manifest's licence names that part.
LICENCES = {
    "blender-bridge": "Proprietary, with its Blender scripts under the MIT licence",
    "gimp-bridge": "Proprietary, with its GIMP scripts under the MIT licence",
    "krita-bridge": "Proprietary, with its Krita scripts under the MIT licence",
    "photoshop-bridge": "Proprietary, with its Photoshop scripts under the MIT licence",
    "substance-designer-bridge": "Proprietary, with its Substance 3D Designer scripts under the MIT licence",
    "substance-painter-bridge": "Proprietary, with its Substance 3D Painter scripts under the MIT licence",
    "zbrush-bridge": "Proprietary, with its Blender scripts under the MIT licence",
}
# Changes to existing notices need explicit review, including the MIT component.
NOTICES = {
    "aseprite-bridge": "fbc0e36698d04526837d8f694077ce5e96ed9b5a9d3a2117a628ffa82443022c",
    "audacity-bridge": "18fbad0091e0d772e2429a1d53ea2c12aaf666c4a9375883a639da4b42dd4e90",
    "behaviour-trees": "0ae514493f2f4cd4ebc9f8f181a29bac1972237884bff0646e56d7006e908f4a",
    "blender-bridge": "3af010eb70a9f5bef34163ca8f10f3f0f5896e4d2708db871b5fc797337e5c0e",
    "camera-kit": "5b613e4b352e821abf375e29eb3cfd831926c7bb7ae20884e74c853a4dad9a3c",
    "dialogue-quests": "8417e0959722cbe1badb1e5d22372139ff3dbb6c6d4674a48307513ef38c41ff",
    "figma-bridge": "b61514831286ab33e8d3881de9dee98a13f8ef74b4c439af6d075f9ab3c0fe33",
    "fmod-bridge": "611a33f41c3103fa65a69d6275dab6fa14098137dc8ed7d0f2a4e0cc301bff49",
    "gimp-bridge": "11585028171d283e11c527b04e9b020dd42e6cc21cd8e8a2cac7c7959f037fc2",
    "houdini-bridge": "f2a0a6a873463d6aec3c44e0e130bd646fc149b0230facf82d9da8be04be9f13",
    "krita-bridge": "866e99fe7af4be6eaae762e8360ef309c4d2355b82e7a51b4f6916bfb57aa9b4",
    "ldtk-bridge": "b62fbb9f56b9a12cb89432b51563a61f7eda67e793dc4ecf08c67aa2f35e0104",
    "magicavoxel-bridge": "3f0109a2eebf82704625bb6f6897cd56d0755bc5c51ad411482371e90bf8fa2a",
    "marvelous-designer-bridge": "4524e3bdf753407fdb7e0b0d7c0ee9cb82bc9716981f3645170f34b1df2d7a4d",
    "maya-bridge": "d5ba17e76f529be5f625f67fcc05a1ae48f2b43793dd8c3b2f1fcdf200f211cd",
    "photoshop-bridge": "1be89d118fc1d8a1a59f77bf9a953dc14f288be55f664cf3ecbe8969309d6ce3",
    "reaper-bridge": "b4a8333f9b544bcdf97cc889d0a8c8d77be9545b3d49150a18e531d03b27d6b6",
    "spine-bridge": "454ea959db26ace0f3ee9ae8dc43e97a1707dd7f7158dd60521bb4104d421f05",
    "substance-designer-bridge": "88e996bcfd1f3d990beb44b0addd0c607ef5c6128aceb9a0bbff5f8809c4fd4e",
    "substance-painter-bridge": "18692adaabda59ec803b4977435ed8c5bc13975b5467d7cbd1d46e46c7a3bf72",
    "tiled-bridge": "da88f66bb2d6e8525edcccc247fe9b20d4242eec9efd9ff6ea0df6fc949dad6a",
    "wwise-bridge": "ff5598f57c9665d77aff0d6a91d8c4bdd61f7d96a9e3373da799c26a0b2e437f",
    "zbrush-bridge": "a1203599af4a35e4bc9fd078363fe1a4b1278764793d89495f84f4ae982ef109",
}


def linked(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return False
    return stat.S_ISLNK(info.st_mode) or bool(
        getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def regular(path):
    require(not linked(path) and path.is_file() and path.stat().st_size <= 1024 * 1024,
            f"expected a source file of at most 1 MiB: {path}")
    raw = path.read_bytes()
    text = raw.decode("utf-8")
    require(not text.startswith("\ufeff") and not re.search(
            r"[\x00-\x08\x0b-\x1f\u202a-\u202e\u2066-\u2069]", text),
            f"use plain UTF-8 with LF endings: {path}")
    return text


def logo(path):
    """The one kind of picture a plugin source holds: its own square logo, as Studio takes it."""
    require(not linked(path) and path.is_file() and path.stat().st_size <= 512 * 1024,
            f"expected a logo of at most 512 KiB: {path}")
    head = path.read_bytes()[:24]
    wide, high = (int.from_bytes(head[at:at + 4], "big") for at in (16, 20))
    require(head[:8] == b"\x89PNG\r\n\x1a\n" and head[12:16] == b"IHDR" and 64 <= wide <= 1024 and wide == high,
            f"expected a square PNG of 64 to 1,024 pixels: {path}")


def inspect_source(folder):
    slug = folder.name
    name(slug, 64)
    require(not linked(folder) and folder.is_dir(), f"expected a plugin folder: {slug}")
    manifest = data(folder / "cashel-plugin.json")
    logos = manifest.get("brand", {}).values()
    paths = set()
    for path in folder.rglob("*"):
        rel = path.relative_to(folder).as_posix().casefold()
        require(not linked(path) and not path.name.startswith(".") and rel not in paths,
                f"unsafe, hidden or duplicate path: {path}")
        paths.add(rel)
        if path.is_dir():
            continue
        if path.relative_to(folder).as_posix() in logos:
            logo(path)
            continue
        require(path.suffix in EXTENSIONS and path.name.casefold() not in
                {"seal.json", "cashel-plugin-files.json"}, f"unexpected source file: {path}")
        text = regular(path)
        if path.suffix == ".json":
            json.loads(text, object_pairs_hook=unique)
    licence = LICENCES.get(slug, "Proprietary")
    if slug in NOTICES:
        notice = folder / f"NOTICE-cashel.{slug}.txt"
        require(notice.is_file() and hashlib.sha256(notice.read_bytes()).hexdigest() == NOTICES[slug],
                f"review the missing or changed notice for {slug}")
        # A bridge's logo is another company's: its notice says whose, and where the drawing came from.
        require(all(file in regular(notice) for file in logos), f"name the logo in the notice of {slug}")
        rights = data(folder / "cashel-rights.json") if logos else {}
        require(all("sha256:" + hashlib.sha256((folder / file).read_bytes()).hexdigest() in rights for file in logos),
                f"give the logo's licence in the rights of {slug}")
    require(manifest.get("id") == "cashel." + slug and manifest.get("maker") == "Cashel"
            and manifest.get("category", "plugin") == "plugin" and manifest.get("licence") == licence,
            f"unexpected maker, licence or identity in {slug}")
    require(manifest.get("skill") == f"skills/{slug}" and manifest.get("docs") == "docs",
            f"unexpected skill or docs in {slug}")
    version = manifest["version"]
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version)
            and f"## {version}" in regular(folder / "docs" / "changes.md").splitlines(),
            f"document the release version in {slug}")
    regular(folder / "docs" / "index.md")
    source = folder / "skills" / slug / "SKILL.md"
    body = regular(source)
    skill(slug, body)
    return body


def check(root=ROOT, sync=False):
    base = root / "first-party"
    skills = root / "skills"
    require(all(p.is_dir() and not linked(p) for p in (root, base, skills)), "expected source directories")
    require({p.name for p in base.iterdir() if p.name != "README.md"} == EXPECTED,
            "update the reviewed set when adding or retiring a first-party plugin")
    checked = {slug:inspect_source(base / slug).encode() for slug in sorted(EXPECTED)}
    for slug, body in checked.items():
        dest = skills / slug / "SKILL.md"
        require(not linked(dest.parent) and not linked(dest), f"refusing a link at {dest}")
        if sync:
            dest.parent.mkdir(exist_ok=True)
            # Replace by rename so a previous hard link cannot redirect the write.
            temp = dest.with_name(".SKILL.md.new")
            with temp.open("xb") as file:
                file.write(body)
            temp.replace(dest)
        require(dest.is_file() and dest.read_bytes() == body,
                f"{slug} skill differs from the plugin, run python scripts/first_party.py --sync")
    return len(checked)


def compare_pack(slug, path, root=ROOT):
    """Compare a locally built package with this checkout, without running it."""
    require(slug in EXPECTED and not linked(path) and path.is_file()
            and path.stat().st_size <= MAX_BYTES, "expected a local first-party package")
    folder = root / "first-party" / slug
    inspect_source(folder)
    inspect_pack(path, data(folder / "cashel-plugin.json"))
    sources = {p.relative_to(folder).as_posix(): p for p in folder.rglob("*") if p.is_file()}
    generated = {"NOTICE", "cashel-plugin-files.json", "docs/REFERENCE.md"}
    with ZipFile(path) as pack:
        require(set(pack.namelist()) == set(sources) | generated, f"unexpected package contents for {slug}")
        for key, file in sources.items():
            require(pack.read(key) == file.read_bytes(), f"package differs from source at {slug}/{key}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--sync", action="store_true", help="refresh only the mirrored SKILL.md files")
    actions.add_argument("--compare", nargs=2, metavar=("SLUG", "PACKAGE"), help="compare a local build with its source")
    args = parser.parse_args()
    print(f"{check(sync=args.sync)} first-party plugins checked")
    if args.compare:
        slug, package = args.compare
        compare_pack(slug, Path(package))
        print(f"{slug} package matches source. Review the generated notice and reference separately.")
