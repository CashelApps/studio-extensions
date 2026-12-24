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

EXTENSIONS = {".json", ".txt", ".md", ".lua", ".luau", ".py", ".glsl"}
# A popup's own preview pictures, kept in one folder and small enough to review.
PICTURES = "pictures"
PICTURE_KINDS = {".png", ".webp"}
PICTURE_BYTES = 128 * 1024
RIGHTS = "cashel-rights.json"
# A plugin's own window page, which Studio opens sealed off from the network.
PAGES = "ui"
PAGE_EXTENSIONS = {".html", ".css", ".js"}
EXPECTED = {"aseprite-bridge", "behaviour-trees", "blender-bridge", "boats-and-sea",
            "boss-fights", "camera-kit", "dialogue-quests", "diggable-worlds",
            "houdini-bridge", "huge-battles", "living-crowds", "melee-combat", "parkour",
            "project-health", "river-tools", "skills-loot", "toon-looks",
            "weapon-workshop", "zbrush-bridge"}
# Changes to existing notices need explicit review, including the MIT component.
NOTICES = {
    "aseprite-bridge": "4bc142e0e9777733ff44e441d7f1b43b85647b241c174a0554ca6ab7320df65c",
    "behaviour-trees": "0ae514493f2f4cd4ebc9f8f181a29bac1972237884bff0646e56d7006e908f4a",
    "blender-bridge": "8e64b4d7808736c74fd3e3894c89eaeeb0ca017958f54f92410460a09ba8feb1",
    "boats-and-sea": "10869363b05a11442359aa6126fca23f23a32d0924f7bc65a5fbfb6fa6cce5e8",
    "boss-fights": "59e047d9a852538d2b77c45fabce2a7ee1e429ea99ba4891bd21bc3e326b9849",
    "camera-kit": "5b613e4b352e821abf375e29eb3cfd831926c7bb7ae20884e74c853a4dad9a3c",
    "dialogue-quests": "8417e0959722cbe1badb1e5d22372139ff3dbb6c6d4674a48307513ef38c41ff",
    "diggable-worlds": "202b71bb6b7dc3a7f7ffec7aead6af11a797d439fa4593658dca5fe988a56d17",
    "houdini-bridge": "79a9b4f46b55262c401763384cd32f968de293e133e3bc1e51f47ee0c78e38b3",
    "huge-battles": "3e55c8fbae13952285fda7c27e1924ea12eebf1c513215c25d35a2056a943025",
    "living-crowds": "c2cf93e601da8f3da544f5123722a5cddcd95ed9ec829f615ba7ec63ad72f966",
    "melee-combat": "4c4ada42557ceb5ab76918b22b981b61f215768f41ec344f95316c1546794fd5",
    "skills-loot": "31b56248aee9822aba816a324570ed5a12f1c9c11b106e2d7578528b405a964e",
    "zbrush-bridge": "a109567b4f2d2d97fcaccd56c60fa37a76762df6467877efa25395cab9805aba",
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


def picture(path):
    """A small PNG or WebP that holds its picture, its colour profile and nothing else, so no file can hide in it."""
    require(not linked(path) and path.is_file() and path.stat().st_size <= PICTURE_BYTES,
            f"expected a picture of at most {PICTURE_BYTES // 1024} KiB: {path}")
    raw = path.read_bytes()
    parts, ends = [], False
    if path.suffix == ".png":
        at, kept = 8, {b"IHDR", b"PLTE", b"tRNS", b"sRGB", b"gAMA", b"cHRM", b"iCCP", b"pHYs", b"IDAT", b"IEND"}
        good = raw.startswith(b"\x89PNG\r\n\x1a\n")
        while good and at + 12 <= len(raw):
            parts.append(raw[at + 4:at + 8])
            at += 12 + int.from_bytes(raw[at:at + 4], "big")
        ends = parts[:1] == [b"IHDR"] and parts[-1:] == [b"IEND"] and parts.count(b"IEND") == 1
    else:
        at, kept = 12, {b"VP8 ", b"VP8L", b"VP8X", b"ALPH", b"ICCP"}
        good = raw[:4] == b"RIFF" and raw[8:12] == b"WEBP"
        while good and at + 8 <= len(raw):
            size = int.from_bytes(raw[at + 4:at + 8], "little")
            parts.append(raw[at:at + 4])
            at += 8 + size + size % 2
        ends = bool(parts) and int.from_bytes(raw[4:8], "little") + 8 == len(raw)
    require(good and ends and at == len(raw) and set(parts) <= kept,
            f"expected a plain PNG or WebP picture, so save it again as one: {path}")
    return "sha256:" + hashlib.sha256(raw).hexdigest()


def rights(folder, pictures):
    """Who made each picture. Studio packs no picture for the Marketplace without it."""
    path = folder / RIGHTS
    declared = data(path) if path.exists() else {}
    for file, digest in pictures.items():
        require(digest in declared, f"say who made {file} in {folder.name}/{RIGHTS}, under {digest}")
    require(set(declared) == set(pictures.values()), f"{folder.name}/{RIGHTS} names a picture that isn't there")
    require(all(row == {"licence": "OwnOriginal", "creator": "Cashel"} for row in declared.values()),
            f"review a picture that Cashel didn't make in {folder.name}/{RIGHTS}")


def inspect_source(folder):
    slug = folder.name
    name(slug, 64)
    require(not linked(folder) and folder.is_dir(), f"expected a plugin folder: {slug}")
    paths = set()
    pictures = {}
    for path in folder.rglob("*"):
        rel = path.relative_to(folder).as_posix().casefold()
        require(not linked(path) and not path.name.startswith(".") and rel not in paths,
                f"unsafe, hidden or duplicate path: {path}")
        paths.add(rel)
        if path.is_dir():
            continue
        if path.suffix in PICTURE_KINDS and path.parent == folder / PICTURES:
            pictures[path.relative_to(folder).as_posix()] = picture(path)
            continue
        paged = path.suffix in PAGE_EXTENSIONS and path.relative_to(folder).parts[0] == PAGES
        require((path.suffix in EXTENSIONS or paged) and path.name.casefold() not in
                {"seal.json", "cashel-plugin-files.json"}, f"unexpected source file: {path}")
        text = regular(path)
        if path.suffix == ".json":
            json.loads(text, object_pairs_hook=unique)
    rights(folder, pictures)
    manifest = data(folder / "cashel-plugin.json")
    licence = ("Proprietary, with its Blender scripts under the MIT licence"
               if slug in {"blender-bridge", "zbrush-bridge"} else "Proprietary")
    if slug in NOTICES:
        notice = folder / f"NOTICE-cashel.{slug}.txt"
        require(notice.is_file() and hashlib.sha256(notice.read_bytes()).hexdigest() == NOTICES[slug],
                f"review the missing or changed notice for {slug}")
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
    # Packing with --marketplace also writes the credits and the file measurements.
    marketplace = {"cashel-credits.json", "cashel-fingerprints.json"}
    with ZipFile(path) as pack:
        names = set(pack.namelist()) - (marketplace - set(sources))
        require(names == set(sources) | generated, f"unexpected package contents for {slug}")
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
