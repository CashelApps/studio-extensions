"""Verify immutable public releases without checking out or running their code."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import os
import re
import stat
import tempfile
from urllib.parse import urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request
from zipfile import ZipFile

from catalog import MAX_BYTES, ROOT, build, require, unique


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def github(path):
    headers = {"Accept":"application/vnd.github+json","User-Agent":"Cashel-extension-review"}
    if os.environ.get("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    req = Request("https://api.github.com/repos/" + path, headers=headers)
    with build_opener(NoRedirect).open(req, timeout=20) as res:
        body = res.read(2_097_153)
        require(len(body) <= 2_097_152, "oversize GitHub metadata")
        return json.loads(body)


def metadata(p, api=github):
    repo, tag = p["repository"], p["tag"]
    release = api(f"{repo}/releases/tags/{tag}")
    require(release.get("immutable") is True and not release["draft"]
            and release["tag_name"] == tag, "publish an immutable release at the submitted tag")
    target = api(f"{repo}/git/ref/tags/{tag}")["object"]
    for _ in range(4):
        if target["type"] == "commit":
            break
        require(target["type"] == "tag" and re.fullmatch("[0-9a-f]{40}", target["sha"]),
                "invalid tag target")
        target = api(f"{repo}/git/tags/{target['sha']}")["object"]
    require(target.get("type") == "commit" and target["sha"] == p["commit"], "wrong source commit")
    assets = [a for a in release["assets"] if a["name"] == p["asset"]]
    require(len(assets) == 1 and assets[0]["size"] == p["bytes"] and
            assets[0].get("digest") == "sha256:" + p["sha256"], "asset, size or digest mismatch")


class ReleaseRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        url = urlsplit(newurl)
        require(url.scheme == "https" and url.netloc in (
            "release-assets.githubusercontent.com", "objects.githubusercontent.com"),
            "unexpected release host")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def inspect_pack(file, p):
    with ZipFile(file) as z:
        info = z.infolist()
        require(0 < len(info) < 5000 and sum(i.file_size for i in info) <= MAX_BYTES, "invalid pack size")
        names = {i.filename for i in info}
        require(len({n.casefold() for n in names}) == len(info), "duplicate pack filename")
        for i in info:
            name = i.filename
            require(not stat.S_ISLNK(i.external_attr >> 16) and not i.is_dir()
                    and not name.startswith("/") and "\\" not in name and ":" not in name
                    and ".." not in PurePosixPath(name).parts and str(PurePosixPath(name)) == name
                    and i.file_size <= MAX_BYTES // 2, "unsafe pack member")
        def read(name):
            require(z.getinfo(name).file_size <= 2_097_152, "oversize manifest")
            return json.loads(z.read(name), object_pairs_hook=unique)
        m = read("cashel-plugin.json")
        files = read("cashel-plugin-files.json")
        require("NOTICE" in names and "seal.json" not in names and m.get("category","plugin") == "plugin"
                and m["id"] == p["id"] == files["plugin"]
                and m["version"] == p["version"] == files["version"]
                and files["cashel_plugin_files"] == 1, "wrong pack identity or kind")
        rows = files["files"]
        require(len(rows) == len(names)-1 and {r["file"] for r in rows} == names - {"cashel-plugin-files.json"},
                "file list does not cover the pack")
        for row in rows:
            with z.open(row["file"]) as member:
                digest = hashlib.file_digest(member, "sha256").hexdigest()
            require(row["bytes"] == z.getinfo(row["file"]).file_size and
                    row["sha256"] == "sha256:" + digest, "file list mismatch")
        return m


def verify(p):
    metadata(p)
    url = f'https://github.com/{p["repository"]}/releases/download/{p["tag"]}/{p["asset"]}'
    digest = hashlib.sha256()
    with tempfile.TemporaryFile() as tmp:
        with build_opener(ReleaseRedirect).open(url, timeout=45) as src:
            while chunk := src.read(65536):
                require(tmp.tell()+len(chunk) <= p["bytes"], "oversize download")
                digest.update(chunk)
                tmp.write(chunk)
        require(tmp.tell() == p["bytes"] and digest.hexdigest() == p["sha256"], "download hash mismatch")
        return inspect_pack(tmp, p)


def changes(current, previous):
    old = {p["id"]:p for p in previous}
    owners = {p["listing"]:p["id"] for p in previous}
    for p in current:
        require(owners.get(p["listing"], p["id"]) == p["id"], "cannot reassign a listing")
        before = old.get(p["id"])
        if p == before:
            continue
        if before:
            require(before["repository"] == p["repository"] and before["listing"] == p["listing"],
                    "changing ownership requires a separate removal and review")
            require(before["version"] != p["version"] and before["tag"] != p["tag"],
                    "submit each update at a new version and tag")
        yield p, before


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", type=Path)
    args = ap.parse_args()
    previous = [json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
                for path in (args.base / "plugins").glob("*/listing.json")] if args.base else []
    report = []
    for p, old in changes(build()["plugins"], previous):
        pack = verify(p)
        repo = "https://github.com/" + p["repository"]
        diff = ("compare/" + old["commit"] + "..." if old else "tree/") + p["commit"]
        report.append(f"### {p['id']} {p['version']}\n[Review source]({repo}/{diff}) · "
                      f"[Release]({repo}/releases/tag/{p['tag']})\n\nSHA-256 \u0060{p['sha256']}\u0060")
        # Never interpolate free-form author text into the Actions report.
        for key in ("studio_parts","game_parts","reaches","connectors","services","skill"):
            if key in pack:
                report.append(f"- Inspect **{key}** in the package manifest")
    if report:
        print("\n".join(report))
        if "GITHUB_STEP_SUMMARY" in os.environ:
            with open(os.environ["GITHUB_STEP_SUMMARY"],"a",encoding="utf-8") as out:
                out.write("\n".join(report) + "\n")
