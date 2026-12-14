"""Build the directory from plain, reviewed files. No third-party packages."""
import argparse
import hashlib
import ipaddress
import json
from pathlib import Path
import re
import time
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
NAME = r"[a-z0-9]+(?:-[a-z0-9]+)*"
FIELD = r"[a-z][a-z0-9_]{0,62}"
DEVICE = r"con|prn|aux|nul|com\d|lpt\d"
SLOT = r"\$\{user_config\.(" + FIELD + r")\}"
NUMBER = r"(?:0|[1-9][0-9]*)"
RELEASE_NAME = r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}"
MAX_BYTES = 512 * 1024 * 1024
RESERVED = {"cashel-studio", "cashel", "ambientcg", "map-data", "asset-packs", "style-skill"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key {key}")
        result[key] = value
    return result


def read(path):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size <= 65536,
            f"expected a regular file up to 64 KiB at {path}")
    value = path.read_text(encoding="utf-8")
    require(not re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\u202a-\u202e\u2066-\u2069]", value),
            f"hidden controls in {path}")
    return value


def data(path):
    return json.loads(read(path), object_pairs_hook=unique)


def shape(obj, required, optional=()):
    require(isinstance(obj, dict), "expected an object")
    missing, extra = set(required) - obj.keys(), obj.keys() - set(required) - set(optional)
    require(not missing and not extra, f"missing {sorted(missing)}, unexpected {sorted(extra)}")


def words(value, size=1024):
    require(isinstance(value, str) and 0 < len(value) <= size and value == value.strip()
            and value.isprintable(), "use one short line of plain text")


def name(value, length):
    require(len(value) <= length and re.fullmatch(NAME, value) and value not in RESERVED
            and not re.fullmatch(DEVICE, value), f"invalid ID {value}")


def https(value):
    words(value, 2048)
    parsed = urlsplit(value)
    host = parsed.hostname or ""
    require(value.startswith("https://") and parsed.netloc == host and len(host) <= 253
            and re.fullmatch(r"(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}", host)
            and not host.endswith((".localhost", ".local", ".internal", ".invalid", ".test"))
            and "\\" not in value and " " not in value and "#" not in value,
            "use a public HTTPS address without credentials or a port")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        return
    raise ValueError("use a public DNS name")


def connector(c, policy):
    shape(c, ["id","title","about","madeBy","needs","link","official"],
          ["setup","bundle","signIn","fields","warning"])
    key = c["id"]
    name(key, 24)
    for k in ("title", "about", "madeBy", "needs", "warning"):
        if k in c:
            words(c[k], 128 if k in ("title", "madeBy") else 1024)
    require(c["official"] is (key in policy["providers"]), "only maintainers can grant provider status")
    https(c["link"])
    require("$" not in c["link"], "the provider link cannot contain placeholders")
    if key in policy["local"]:
        raw = (json.dumps(c, ensure_ascii=False, indent=2) + "\n").encode()
        require(hashlib.sha256(raw).hexdigest() == policy["local"][key],
                "a bundled local connector changed, review its executable setup separately")
        return
    require("bundle" not in c, "community connectors must be hosted")
    setup = c.get("setup")
    shape(setup, ["url"], ["headers","oauth"])
    https(setup["url"])
    require("?" not in setup["url"] or urlsplit(setup["url"]).query == "login",
            "do not put tokens in the address")
    require(c.get("signIn", False) is ("oauth" in setup), "signIn must match OAuth")
    fields = {}
    require(isinstance(c.get("fields", []), list) and len(c.get("fields", [])) <= 16, "too many inputs")
    for field in c.get("fields", []):
        shape(field, ["key","title","description","required","type"], ["sensitive","default","choices"])
        f = field["key"]
        require(re.fullmatch(FIELD, f) and not re.fullmatch(DEVICE, f)
                and f not in fields and field["type"] == "string", "invalid input")
        for k in ("title","description"):
            words(field[k])
        require(isinstance(field["required"], bool) and isinstance(field.get("sensitive",False), bool), "invalid flag")
        if "default" in field or "choices" in field:
            require(not field.get("sensitive") and isinstance(field.get("choices"), list), "no secret defaults")
            for ch in field["choices"]:
                shape(ch, ["value","title"])
                words(ch["title"])
                require(re.fullmatch(r"[a-zA-Z0-9_/-]+", ch["value"]), "invalid choice")
            require(field.get("default") in [ch["value"] for ch in field["choices"]], "unknown default")
        fields[f] = field
    used = set()
    for f in re.findall(SLOT, setup["url"]):
        require(f in fields and fields[f].get("choices"), "only fixed choices may go into a path")
        used.add(f)
    require("$" not in re.sub(SLOT, "", setup["url"]), "unknown placeholder")
    for k, v in setup.get("headers", {}).items():
        require(re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]{0,63}", k) and k.lower() not in
                ("host","connection","content-length","transfer-encoding","cookie","proxy-authorization"),
                "invalid header")
        match = re.fullmatch(r"(?:Bearer )?" + SLOT, v)
        require(match and fields.get(match[1],{}).get("sensitive"), "headers must use secret placeholders")
        used.add(match[1])
    if "oauth" in setup:
        oauth = setup["oauth"]
        if "clientName" in oauth:
            require(oauth == {"clientName": "Cashel Studio"}, "invalid sign-in client")
        else:
            shape(oauth, ["clientId","clientSecret","callbackUrl"], ["scope"])
            require(re.fullmatch(r"http://localhost:[1-9][0-9]{3,4}/callback", oauth["callbackUrl"])
                    and urlsplit(oauth["callbackUrl"]).port is not None, "invalid local callback")
            words(oauth.get("scope","none"))
            scope = oauth.get("scope", "")
            require(not scope.startswith("!") and "$" not in scope, "use a literal OAuth scope")
            for k in ("clientId","clientSecret"):
                match = re.fullmatch(SLOT, oauth[k])
                require(match and match[1] in fields and (k == "clientId" or fields[match[1]].get("sensitive")),
                        "OAuth must use user input")
                used.add(match[1])
    require(used == fields.keys(), "inputs do not match setup")


def skill(key, body):
    name(key, 64)
    match = re.fullmatch(r"---\nname: ([^\n]+)\ndescription: ([^\n]+)\n---\n+(.+)", body, re.S)
    require(match and match[1] == key and match[3].strip(), "skill name, description or body is missing")
    words(match[2], 512)
    require(match[2] not in (">", "|", ">-", "|-")
            and not re.fullmatch(r"""(["'])\s*\1""", match[2]),
            "write a non-empty description on the same line")
    heading = re.match(r"# ([^\n]+)", match[3])
    title = heading[1] if heading else key.replace("-", " ").title()
    words(title, 128)
    return dict(id=key, title=title, about=match[2], markdown=body)


def plugin(p):
    shape(p, ["id","version","title","about","listing","repository","commit","tag","asset","sha256","bytes"])
    parts = p["id"].split(".")
    require(len(parts) >= 2 and len(p["id"]) <= 64, "use a publisher.plugin ID")
    for part in (parts[1:] if parts[0] == "cashel" else parts):
        name(part, 64)
    words(p["title"], 128)
    words(p["about"])
    require(len(p["listing"]) <= 130 and re.fullmatch("@" + NAME + "/" + NAME, p["listing"])
            and all(len(part) <= 80 for part in p["listing"][1:].split("/")),
            "expected @handle/slug with at most 80 characters per part")
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}", p["repository"])
            and ".." not in p["repository"], "expected owner/repo")
    if parts[0] == "cashel" or p["listing"].startswith("@cashel/"):
        require(p["repository"].lower().startswith("cashelapps/"), "reserved Cashel identity")
    require(len(p["version"]) <= 64 and re.fullmatch(r"\.".join([NUMBER]*3) +
            r"(?:-[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)?", p["version"]), "invalid version")
    require(re.fullmatch("[a-f0-9]{40}", p["commit"]) and re.fullmatch("[a-f0-9]{64}", p["sha256"]),
            "use the full commit and SHA-256")
    for k in ("tag","asset"):
        require(re.fullmatch(RELEASE_NAME, p[k]) and ".." not in p[k], "unsafe asset or tag")
    require(p["asset"].endswith(".cashelplugin") and type(p["bytes"]) is int and
            0 < p["bytes"] <= MAX_BYTES, "invalid pack name or size")


def entries(root, folder, filename):
    base = root / folder
    require(base.is_dir() and not base.is_symlink(), f"missing {folder}")
    for path in sorted(base.iterdir()):
        if path.name == "README.md" and path.is_file() and not path.is_symlink():
            continue
        require(not path.is_symlink() and path.is_dir() and list(path.iterdir()) == [path / filename],
                f"expected only {filename} in {path}")
        yield path.name, path / filename


def build(root=ROOT, commit="0"*40, now=None):
    require(re.fullmatch("[0-9a-f]{40}", commit), "expected a full source commit")
    policy = data(root / "curation.json")
    shape(policy, ["order","providers","local"])
    rows = {}
    for key, path in entries(root, "connectors", "connector.json"):
        row = data(path)
        require(row.get("id") == key, f"ID must match {path}")
        connector(row, policy)
        rows[key] = row
    order = policy["order"]
    require(len(order) == len(set(order)) and set(order) <= rows.keys()
            and set(policy["providers"]) <= rows.keys() and set(policy["local"]) <= rows.keys(),
            "curation refers to a missing or duplicate connector")
    connectors = [rows[k] for k in order + sorted(rows.keys() - set(order))]
    skills = [skill(k, read(p)) for k, p in entries(root, "skills", "SKILL.md")]
    plugins = []
    for key, path in entries(root, "plugins", "listing.json"):
        p = data(path)
        require(p.get("id") == key, f"ID must match {path}")
        plugin(p)
        plugins.append(p)
    require(len({p["listing"] for p in plugins}) == len(plugins), "duplicate listing")
    all_ids = [item["id"] for item in connectors + skills + plugins]
    require(len(set(all_ids)) == len(all_ids), "duplicate extension ID")
    now = int(time.time()) if now is None else now
    return dict(schemaVersion=1, issuedAt=now, expiresAt=now+28*86400,
                sourceCommit=commit, connectors=connectors, skills=skills, plugins=plugins)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--commit", default="0"*40)
    ap.add_argument("--output", type=Path)
    args = ap.parse_args()
    catalog = build(commit=args.commit)
    body = json.dumps(catalog, separators=(",",":"), ensure_ascii=False)
    require(len(json.dumps(dict(payload=body,signature="0"*128), ensure_ascii=False).encode()) <= 2*1024*1024,
            "catalogue exceeds 2 MiB")
    if args.output:
        args.output.write_text(body, encoding="utf-8")
    print(", ".join(f"{len(catalog[k])} {k if len(catalog[k]) != 1 else k[:-1]}" for k in ("connectors","plugins","skills")))
