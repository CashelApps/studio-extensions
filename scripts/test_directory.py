from copy import deepcopy
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

import catalog
import releases


def listing():
    return dict(id="sample.camera", title="Camera", about="Follow a moving character.",
                version="1.0.0", repository="sample/camera", tag="v1.0.0",
                listing="@sample/camera", asset="camera.cashelplugin",
                commit="a"*40, sha256="b"*64, bytes=123)


def pack(tampered=False):
    stream = BytesIO()
    m = {"id":"sample.camera","name":"Camera","version":"1.0.0"}
    files = {"NOTICE":b"fixture","cashel-plugin.json":json.dumps(m).encode()}
    record = dict(cashel_plugin_files=1, plugin=m["id"], version=m["version"],
                  files=[dict(file=k, bytes=len(v), sha256="sha256:"+sha256(v).hexdigest())
                         for k,v in files.items()])
    with ZipFile(stream, "w") as archive:
        archive.writestr("cashel-plugin-files.json", json.dumps(record))
        if tampered:
            files["NOTICE"] = b"changed"
        for k, v in files.items():
            archive.writestr(k,v)
    stream.seek(0)
    return stream


class Directory(unittest.TestCase):
    def test_build(self):
        rows = catalog.build(now=12)
        self.assertEqual(rows["expiresAt"] - rows["issuedAt"], 28*86400)
        self.assertEqual(rows, catalog.build(now=12))
        self.assertIn("blender", [c["id"] for c in rows["connectors"]])

    def test_discovery(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            for folder in ("plugins","skills","connectors"):
                (root/folder).mkdir()
            (root/"curation.json").write_text('{"order":[],"providers":[],"local":{}}')
            target = root/"plugins"/"sample.camera"
            target.mkdir()
            (target/"listing.json").write_text(json.dumps(listing()))
            self.assertEqual(catalog.build(root)["plugins"], [listing()])
            (target/"stray").touch()
            with self.assertRaises(ValueError):
                catalog.build(root)

    def test_skill(self):
        good = "---\nname: qa-review\ndescription: Check menus.\n---\n# Menu check\nRead the options."
        self.assertEqual(catalog.skill("qa-review", good)["title"], "Menu check")
        for bad in [good.replace("qa-review","other"),good[:20],good.replace("Check menus.","")]:
            with self.assertRaises(ValueError):
                catalog.skill("qa-review",bad)
        for empty in (">", "|", ">-", "|-", "''", '""', '"  "', "'  '"):
            with self.assertRaises(ValueError):
                catalog.skill("qa-review",good.replace("Check menus.",empty))

    def test_connected_inputs(self):
        policy = {"providers":[],"local":{}}
        c = dict(id="sample",title="Sample",about="A connector",needs="An account",official=False,
                 link="https://example.com",madeBy="Example",setup=dict(url="https://example.com/mcp"))
        catalog.connector(c,policy)
        for override in [dict(official=True),dict(setup={"command":"node"}),dict(setup={"url":"http://127.0.0.1"}),
                         dict(link="https://example.com/$value"),dict(link="https://example.com/#"),
                         dict(setup={"url":"https://example.com/?"}),
                         dict(setup={"url":"https://user@example.com"}),dict(id="cashel-studio"),
                         dict(fields=[] ,setup={**c["setup"],"headers":{"Authorization":"Bearer secret"}})]:
            with self.assertRaises(ValueError):
                catalog.connector({**c,**override},policy)

    def test_windows_device_names_are_not_input_files(self):
        policy = catalog.data(catalog.ROOT/"curation.json")
        body = (catalog.ROOT/"connectors"/"hubspot"/"connector.json").read_text(encoding="utf-8")
        for key in ("nul", "con", "aux", "com1", "lpt9"):
            with self.assertRaisesRegex(ValueError, "invalid input"):
                catalog.connector(json.loads(body.replace("client_secret",key)),policy)

    def test_oauth_scope_is_literal(self):
        policy = catalog.data(catalog.ROOT/"curation.json")
        row = catalog.data(catalog.ROOT/"connectors"/"hubspot"/"connector.json")
        row["setup"]["oauth"]["scope"] = "read write"
        catalog.connector(row, policy)
        for value in ("!command", "$variable"):
            row["setup"]["oauth"]["scope"] = value
            with self.assertRaises(ValueError):
                catalog.connector(row, policy)

    def test_local_program_is_frozen(self):
        row = deepcopy(next(c for c in catalog.build()["connectors"] if c["id"] == "meshy"))
        row["setup"]["args"].append("--something")
        with self.assertRaises(ValueError):
            catalog.connector(row, catalog.data(catalog.ROOT/"curation.json"))

    def test_plugin(self):
        p = listing()
        catalog.plugin(p)
        catalog.plugin({**p, "listing":"@author/" + "a"*80})
        for override in [dict(repository="../bad"),dict(tag="latest/branch"),dict(bytes=-2),dict(asset="../plugin.cashelplugin"),
                         dict(listing="@author/"+"a"*81),dict(listing="@"+"a"*81+"/camera"),
                         dict(id="cashel.camera"),dict(listing="@cashel/camera"),
                         dict(url="https://other.example"),dict(sha256="b"*63),dict(commit="main"),dict(listing="@some/../one")]:
            with self.assertRaises(ValueError):
                catalog.plugin({**p,**override})

    def test_release(self):
        p = listing()
        release = dict(immutable=True,draft=False,tag_name=p["tag"],
                       assets=[dict(name=p["asset"],size=p["bytes"],digest="sha256:"+p["sha256"])])
        target = dict(type="commit",sha=p["commit"])
        def api(path):
            return {"object":target} if "/git/" in path else release
        releases.metadata(p,api)
        for override in [dict(commit="c"*40),dict(sha256="a"*64),dict(bytes=200)]:
            with self.assertRaises(ValueError):
                releases.metadata({**p,**override},api)
        release["immutable"] = False
        with self.assertRaises(ValueError):
            releases.metadata(p,api)

    def test_inspection(self):
        self.assertEqual(releases.inspect_pack(pack(),listing())["id"],"sample.camera")
        with self.assertRaises(ValueError):
            releases.inspect_pack(pack(tampered=True),listing())
        with self.assertRaises(ValueError):
            releases.inspect_pack(pack(), {**listing(),"version":"1.1.0"})

    def test_ownership(self):
        p = listing()
        updated = {**p,"tag":"v1.1.0","version":"1.1.0","commit":"f"*40}
        self.assertEqual(list(releases.changes([updated],[p])), [(updated,p)])
        for bad in [{**updated,"repository":"another/camera"},{**updated,"listing":"@other/camera"},
                    {**updated,"id":"new.camera","repository":"new/camera"},
                    {**updated,"version":p["version"]}]:
            with self.assertRaises(ValueError):
                list(releases.changes([bad],[p]))
