"""Run with python3 scripts/test_sound_bridges.py. Node runs the actual FMOD expressions."""

from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Event
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1] / "first-party"


def script(app, file="event.py"):
    return ROOT / (app + "-bridge") / app / file


def load(app):
    spec = importlib.util.spec_from_file_location(app, script(app))
    module = importlib.util.module_from_spec(spec)
    # The plugin directory must stay byte-for-byte ready for packaging.
    with patch.object(sys, "path", sys.path.copy()), patch.object(sys, "dont_write_bytecode", True):
        spec.loader.exec_module(module)
    return module


fmod, wwise = load("fmod"), load("wwise")
import cue_job as kit  # Imported from the plugin by event.py.


class Terminal:
    """A managed-object stand-in. The editor expression runs in Node, including edits."""

    path = "event:/Player/Step"
    location = "/projects/first/Audio.fspro"
    level = -6
    fail = False

    def connect(self, address, timeout):
        assert address == ("127.0.0.1", 3663) and timeout <= 3
        return self

    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass

    def sendall(self, script):
        self.sent = script
        prelude = r"""
const sample = name => ({
    entity:"SingleSound", audioFile:{getAssetPath:() => "Footsteps/" + name + ".wav"}, weight:2
});
const master = {id:"master-id",volume:LEVEL};
const selected = {
    entity:"Event", id:"event-id", getPath:() => PATH, masterTrack:{mixerGroup:master},
    groupTracks:[
        {mixerGroup:{volume:-2}, modules:[
            {entity:"MultiSound", sounds:[sample("left"),sample("right")], playlistMode:1,
             start:.25, parameterConditions:[{parameter:{name:"Speed"},minimum:1,maximum:9}]}]},
        {mixerGroup:{volume:0,automators:[{name:"volume",automationCurves:[{
            parameter:{presetOwner:{name:"Drive"}},automationPoints:[{position:0,value:-20},{position:1,value:0}]
        }]}]}, modules:[sample("thump")]}
    ],
    timeline:{markers:[
        {entity:"TempoMarker",tempo:120,timeSignatureUpper:3,position:.5},
        {entity:"NamedMarker",name:"Drop",position:6}
    ]}
};
const studio = {project:{filePath:LOCATION, lookup:path => path == selected.getPath() ? selected : undefined},
                window:{browserSelection:() => [selected]}};
const answer =
"""
        result = subprocess.run(
            ["node", "-"],
            input=prelude.replace("LEVEL", str(self.level)).replace("LOCATION", json.dumps(self.location))
            .replace("PATH", json.dumps(self.path))
            + script.decode() + "\nconsole.log(JSON.stringify({answer,level:master.volume}));",
            capture_output=True, text=True, check=True, timeout=5)
        reply = json.loads(result.stdout)
        self.level = reply["level"]
        self.reply = b"log(): ready\0out(): " + reply["answer"].encode() + b"\r\n\r\n\0"
        if self.fail:
            self.reply = b"error(): secret local file\0"

    def settimeout(self, timeout):
        assert 0 < timeout <= 8

    def recv(self, n):
        result, self.reply = self.reply[:27], self.reply[27:]
        return result


def guid(i):
    return "{00000000-0000-0000-0000-%012d}" % i


def ref(i):
    return {"id": guid(i)}


class Authoring:
    """Return just the fields requested on the WAAPI HTTP endpoint."""

    path = r"\Events\Default Work Unit\Step"
    location = r"C:\projects\first\Audio.wproj"

    def __init__(self):
        self.nodes = {}
        self.sock = self
        self.interrupted = Event()
        self.children = {}
        self.writes = []
        self.add(1, "Event", path=self.path)
        self.add(2, "Action", parent=1, ActionType=1, Target=ref(3), Delay=.25)
        self.add(3, "RandomSequenceContainer", Volume=-6, Pitch=0, InitialDelay=0, RandomOrSequence=1,
                 NormalOrShuffle=1, RandomAvoidRepeating=True, RandomAvoidRepeatingCount=1,
                 PlayMechanismStepOrContinuous=1, Playlist=[ref(5), ref(4)], RTPC=[ref(6)])
        self.add(4, "Sound", parent=3, originalRelativeFilePath="SFX\\left.wav", Weight=25, Volume=0, Pitch=0, InitialDelay=0)
        self.add(5, "Sound", parent=3, originalRelativeFilePath="SFX/right.wav", Weight=75, Volume=-10, Pitch=1200, InitialDelay=0)
        self.add(6, "RTPC", PropertyName="Volume", ControlInput=ref(7), Curve=ref(8))
        self.add(7, "GameParameter", name="Speed")
        self.add(8, "Curve", points=[dict(x=1, y=-20, shape="Linear"), dict(x=2, y=0, shape="Linear")])
        self.add(9, "Action", parent=1, ActionType=1, Target=ref(10), Delay=0)
        self.add(10, "MusicSegment", Volume=-2, Tempo=120, TimeSignatureUpper=3, TimeSignatureLower=4,
                 PlaybackSpeed=1, Cues=[ref(11), ref(12)])
        self.add(11, "MusicCue", TimeMs=500, CueType=0)
        self.add(12, "MusicCue", name="Drop", TimeMs=6000, CueType=2)
        self.add(13, "MusicTrack", parent=10, MusicTrackType=0, Volume=0)
        self.add(14, "AudioFileSource", parent=13, originalRelativeFilePath="SFX/thump.wav")

    def add(self, i, kind, parent=None, name="Item", **props):
        self.nodes[guid(i)] = dict(id=guid(i), type=kind, name=name, **props)
        if parent:
            self.children.setdefault(guid(parent), []).append(guid(i))

    def connect(self, host, port, timeout):
        assert (host, port) == ("127.0.0.1", 8090) and 0 < timeout <= 4
        return self

    def shutdown(self, _):
        self.interrupted.set()

    def request(self, method, endpoint, payload, headers):
        assert (method, endpoint) == ("POST", "/waapi")
        data = json.loads(payload)
        uri, args = data["uri"], data["args"]
        if uri == "ak.wwise.core.getProjectInfo":
            self.payload = {"id": guid(100), "path": self.location}
            return
        if uri == "ak.wwise.core.object.setProperty":
            assert args.keys() == {"object", "property", "value"} and args["property"] == "Volume"
            self.writes.append(args)
            self.nodes[args["object"]]["Volume"] = args["value"]
            self.payload = {}
            return
        if uri == "ak.wwise.ui.getSelectedObjects":
            key, ids = "objects", [guid(1)]
        else:
            assert uri == "ak.wwise.core.object.get"
            source = args["from"]
            if "path" in source:
                assert source["path"] == [self.path]
                ids = [guid(1)]
            else:
                ids = source["id"]
            if "transform" in args:
                assert args["transform"] == [{"select": ["children"]}]
                ids = [child for i in ids for child in self.children.get(i, [])]
            key = "return"
        rows = [self.nodes[i] for i in ids]
        self.payload = {key: [{f: row[f.lstrip("@")] for f in data["options"]["return"]
                               if f.lstrip("@") in row} for row in rows]}

    status = 200

    def getresponse(self):
        return self

    def __enter__(self):
        return self

    def read(self, n):
        return json.dumps(self.payload).encode()[:n]

    def __exit__(self, *args):
        pass

    def close(self):
        pass


class SoundBridges(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve()
        self.fm, self.ww = Terminal(), Authoring()
        fm = patch.object(fmod.socket, "create_connection", self.fm.connect)
        ww = patch.object(wwise, "HTTPConnection", self.ww.connect)
        for service in [fm, ww]:
            service.start()
            self.addCleanup(service.stop)

    def job(self, app, watch=False, **kwargs):
        self.app = app
        plugin = "cashel." + app.__name__ + "-bridge"
        self.folder = self.root / "jobs" / os.urandom(12).hex()
        self.back = self.folder / "back" / "foot.cue"
        self.report = self.folder / "said.json"
        self.work = self.root / "work" / plugin / "demo" / "foot"
        self.back.parent.mkdir(parents=True)
        self.work.parent.mkdir(parents=True, exist_ok=True)
        (self.folder / "out").mkdir()
        args = {"sounds": {"left": "foot"}, "parameters": {"Drive": "player.drive"}, **kwargs}
        objects = []
        for asset in args.get("assets", ["foot"]):
            name = f"out/{asset}.wav"
            (self.folder / name).write_bytes(b"RIFF\x04\0\0\0WAVE")
            suffix = "wav" if objects else "cue"
            objects.append(dict(asset=asset, kind="sound", link="demo/" + asset, file=name,
                                back=f"back/{asset}.{suffix}"))
        action = "watch" if watch else "import"
        value = dict(layout=1, job=self.folder.name, plugin=plugin, tool=f"{action}_{app.__name__}_event",
                     way="open" if watch else "job", game="demo", objects=objects, arguments=args,
                     work=str(self.work.parent))
        (self.folder / "job.json").write_text(json.dumps(value))
        return value

    def invoke(self):
        kit.run(self.folder, self.app.__name__, self.app)

    def test_standalone_files(self):
        self.assertEqual(script("fmod", "cue_job.py").read_bytes(), script("wwise", "cue_job.py").read_bytes())
        for app in ("fmod", "wwise"):
            script_path = script(app)
            self.job(fmod if app == "fmod" else wwise, event="../invalid")
            result = subprocess.run([sys.executable, "-I", "-S", "-B", str(script_path), str(self.folder)],
                                    env={**os.environ, "CASHEL_BRIDGE_JOB": str(self.folder)},
                                    capture_output=True, timeout=5)
            self.assertEqual(result.returncode, 1)
            self.assertNotIn(str(self.root), self.report.read_text())
            self.assertFalse(self.back.exists())

    def test_fmod_selection_layers_conditions_curve_and_music(self):
        self.job(fmod, assets=["foot", "right"])
        self.invoke()
        cue = json.loads(self.back.read_bytes())
        self.assertEqual(cue["imported"], self.fm.path)
        self.assertEqual(cue["dials"], {"speed": "speed", "drive": "player.drive"})
        feet, thump = cue["layers"]
        self.assertEqual(feet["when"]["speed"], [1, 9])
        self.assertEqual(feet["delay"], .25)
        self.assertEqual(feet["pick"], "random")
        self.assertEqual([s["sound"] for s in feet["sounds"]], ["foot", "right"])
        self.assertEqual(thump["follow"]["drive"]["volume"], [[0, .1], [1, 1]])
        self.assertEqual(cue["music"], dict(tempo=120, beats_per_bar=3, first_beat=.5, marks={"drop": 6}))
        self.assertNotIn("Footsteps", str(cue))
        self.assertEqual(list(self.back.parent.iterdir()), [self.back])

    def test_fmod_quoted_path_is_data_and_edit_requires_local_review(self):
        self.fm.path = 'event:/Player/"); throw Error("no"); //'
        self.job(fmod, event=self.fm.path, level_db=-12)
        self.invoke()
        self.assertFalse(self.back.exists())
        self.assertEqual(self.fm.level, -6)
        self.assertEqual(self.fm.sent.count(b"\n"), 1)
        (self.work / "REVIEW.txt").rename(self.work / "APPROVED.txt")
        self.invoke()
        self.assertEqual(self.fm.level, -12)
        self.assertAlmostEqual(json.loads(self.back.read_bytes())["volume"], 10 ** (-12 / 20))

    def test_wwise_random_weights_pitch_rtpc_and_music(self):
        self.job(wwise)
        self.invoke()
        cue = json.loads(self.back.read_bytes())
        feet, music = cue["layers"]
        self.assertEqual(feet["pick"], "random")
        self.assertEqual(feet["delay"], .25)
        self.assertEqual(feet["follow"], {"speed": {"volume": [[1, .1], [2, 1]]}})
        self.assertEqual([s["weight"] for s in feet["sounds"]], [25, 75])
        self.assertEqual(feet["sounds"][1]["speed"], 2)
        self.assertEqual(cue["music"], dict(tempo=120, beats_per_bar=3, first_beat=.5, marks={"drop": 6}))
        self.assertEqual(music["sounds"][0]["sound"], "thump")
        self.assertEqual(self.ww.writes, [])

    def test_wwise_sequence_follows_author_playlist_and_blend_layers(self):
        self.ww.nodes[guid(3)]["RandomOrSequence"] = 0
        self.job(wwise, event=self.ww.path)
        self.invoke()
        layer = json.loads(self.back.read_bytes())["layers"][0]
        self.assertEqual(layer["pick"], "in_turn")
        self.assertEqual([s["sound"] for s in layer["sounds"]], ["right", "foot"])
        self.ww.nodes[guid(3)]["type"] = "BlendContainer"
        self.invoke()
        self.assertEqual(len(json.loads(self.back.read_bytes())["layers"]), 3)

    def test_wwise_level_approval_exact_target_and_once(self):
        self.job(wwise, event=self.ww.path, level_db=-10)
        self.invoke()
        self.assertEqual(self.ww.writes, [])
        self.assertIn(str(self.work / "REVIEW.txt"), json.loads(self.report.read_bytes())["says"])
        approved = self.work / "APPROVED.txt"
        (self.work / "REVIEW.txt").rename(approved)
        self.job(wwise, event=self.ww.path, level_db=-11)
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.assertEqual(self.ww.writes, [])
        self.job(wwise, event=self.ww.path, level_db=-10)
        self.invoke()
        self.assertFalse(approved.exists())
        (self.work / "REVIEW.txt").rename(approved)
        self.invoke()
        self.assertEqual(self.ww.writes, [{"object": guid(3), "property": "Volume", "value": -10}])
        self.assertAlmostEqual(json.loads(self.back.read_bytes())["layers"][0]["volume"], 10 ** (-10 / 20))
        self.invoke()
        self.assertEqual(len(self.ww.writes), 1)

    def test_review_names_the_project_target_and_levels(self):
        for app, editor, level, target in [(fmod, self.fm, -9, "the event's master track"),
                                           (wwise, self.ww, -9.5, 'RandomSequenceContainer "Item"')]:
            self.job(app, event=editor.path, level_db=level)
            self.invoke()
            lines = (self.work / "REVIEW.txt").read_text().splitlines()
            name = editor.location.replace("\\", "/").split("/")[-1]
            for line in (f"Project: {name}", f"Event: {editor.path}", f"What changes: {target}",
                         "Level now: -6 dB", f"New level: {level} dB"):
                self.assertIn(line, lines)

    def test_a_proposal_being_read_is_not_swapped_for_another(self):
        for app, editor in [(fmod, self.fm), (wwise, self.ww)]:
            self.job(app, event=editor.path, level_db=-10)
            self.invoke()
            review = self.work / "REVIEW.txt"
            first = review.read_bytes()
            self.job(app, event=editor.path, level_db=0)
            with self.assertRaisesRegex(kit.Problem, "waiting in REVIEW.txt"):
                self.invoke()
            self.assertEqual(review.read_bytes(), first)
            # The same request may ask again, and the person's own delete lets another in.
            self.job(app, event=editor.path, level_db=-10)
            self.invoke()
            self.assertEqual(review.read_bytes(), first)
            review.unlink()
            self.job(app, event=editor.path, level_db=0)
            self.invoke()
            self.assertIn("New level: 0 dB", review.read_text())
            # Nobody reads one for an hour.
            hours = time.time() - 2 * 3600
            os.utime(review, (hours, hours))
            self.job(app, event=editor.path, level_db=-10)
            self.invoke()
            self.assertEqual(review.read_bytes(), first)
        self.assertEqual(self.ww.writes, [])

    def test_approval_expires_and_cannot_move_to_another_target(self):
        self.job(wwise, event=self.ww.path, level_db=-10)
        self.invoke()
        approval = self.work / "APPROVED.txt"
        (self.work / "REVIEW.txt").rename(approval)
        self.ww.nodes[guid(15)] = dict(self.ww.nodes[guid(3)], id=guid(15))
        self.ww.children[guid(15)] = self.ww.children[guid(3)]
        self.ww.nodes[guid(2)]["Target"] = ref(15)
        with self.assertRaisesRegex(kit.Problem, "request changed"):
            self.invoke()
        self.ww.nodes[guid(2)]["Target"] = ref(3)
        self.invoke()
        (self.work / "REVIEW.txt").rename(approval)
        os.utime(approval, (1, 1))
        with self.assertRaisesRegex(kit.Problem, "expired"):
            self.invoke()
        self.assertEqual(self.ww.writes, [])
        self.assertFalse(self.back.exists())

    def test_project_copies_cannot_use_the_same_approval_or_watch(self):
        for app, editor in [(fmod, self.fm), (wwise, self.ww)]:
            self.job(app, event=editor.path, level_db=-9)
            self.invoke()
            review = self.work / "REVIEW.txt"
            digest = sha256(editor.location.encode()).hexdigest()
            self.assertNotIn("projects", review.read_text())
            self.assertIn(digest, review.read_text())
            review.rename(self.work / "APPROVED.txt")
            editor.location = editor.location.replace("first", "second")
            with self.assertRaisesRegex(kit.Problem, "request changed"):
                self.invoke()
            self.assertFalse(self.back.exists())
            self.assertFalse((self.work / "APPROVED.txt").exists())
            self.assertEqual(self.fm.level, -6)
            self.assertEqual(self.ww.writes, [])

            self.job(app, watch=True)

            def switch(_):
                self.assertIn("second", editor.location)
                editor.location = editor.location.replace("second", "first")

            with patch.object(kit.time, "sleep", switch), patch.object(sys, "argv", ["event.py", str(self.folder)]), \
                    patch.dict(os.environ, CASHEL_BRIDGE_JOB=str(self.folder)), self.assertRaises(SystemExit):
                kit.main(app.__name__, app)
            self.assertFalse((self.work / "WATCHING.txt").exists())
            self.assertIn("project", json.loads(self.report.read_bytes())["problem"])
            self.assertIn("project", (self.work / "Status.txt").read_text())
            for path in (self.back, self.report, self.work / "Status.txt"):
                self.assertNotIn("projects", path.read_text())
                self.assertNotIn(digest, path.read_text())

    def test_recheck_project_immediately_before_editing(self):
        for app, editor in [(fmod, self.fm), (wwise, self.ww)]:
            self.job(app, event=editor.path, level_db=-9)
            self.invoke()
            (self.work / "REVIEW.txt").rename(self.work / "APPROVED.txt")
            write = app.edit

            def swap_then_edit(*args):
                editor.location = editor.location.replace("first", "second")
                write(*args)

            with patch.object(app, "edit", swap_then_edit), self.assertRaisesRegex(kit.Problem, "Check the live level"):
                self.invoke()
            self.assertFalse(self.back.exists())
            self.assertEqual(self.ww.writes, [])
            self.assertEqual(self.fm.level, -6)

    def test_approval_is_specific_to_the_sound_and_parameter_mappings(self):
        for changed in ({"sounds": {"left": "foot", "right": "other"}},
                        {"parameters": {"Speed": "player.drive"}}, {"assets": ["foot", "right"]}):
            self.job(wwise, event=self.ww.path, level_db=-10)
            self.invoke()
            (self.work / "REVIEW.txt").rename(self.work / "APPROVED.txt")
            self.job(wwise, event=self.ww.path, level_db=-10, **changed)
            with self.assertRaisesRegex(kit.Problem, "request changed"):
                self.invoke()
            self.assertEqual(self.ww.writes, [])
            self.assertFalse(self.back.exists())

    def test_work_directory_spelling_must_be_exact(self):
        self.job(wwise)
        self.work.mkdir()
        for folder in [self.work, self.work.parent]:
            self.assertEqual(kit.exact_directory(folder), folder)
            with self.assertRaisesRegex(kit.Problem, "differs in case"):
                kit.exact_directory(folder.with_name(folder.name.upper()))

    def test_slow_http_response_is_interrupted_at_absolute_deadline(self):
        project = wwise.Project()
        project.deadline = time.monotonic() + .1
        with patch.object(self.ww, "read", lambda _: self.ww.interrupted.wait(2)), self.assertRaises(kit.Problem):
            project.location()
        self.assertTrue(self.ww.interrupted.is_set())

    def test_unverified_edit_is_never_retried_or_published(self):
        self.job(wwise, event=self.ww.path, level_db=-10)
        self.invoke()
        approval = self.work / "APPROVED.txt"
        (self.work / "REVIEW.txt").rename(approval)
        with patch.object(wwise, "edit", side_effect=TimeoutError("secret")) as edit:
            with self.assertRaisesRegex(kit.Problem, "Check the live level"):
                self.invoke()
        edit.assert_called_once()
        self.assertFalse(self.back.exists())
        self.assertFalse(approval.exists())

    def test_inspect_writes_no_cue_or_level(self):
        for app in (wwise, fmod):
            self.job(app, inspect=True, parameters={})
            self.invoke()
            self.assertIn("Speed", json.loads(self.report.read_bytes())["says"])
            self.assertFalse(self.back.exists())
            self.job(app, inspect=True, level_db=-9)
            with self.assertRaises(kit.Problem):
                self.invoke()
        self.assertEqual(self.ww.writes, [])

    def test_watch_start_failure_survives_cleanup_without_replacing_an_active_status(self):
        for app in [wwise, fmod]:
            self.job(app, watch=True)
            status = self.work / "Status.txt"
            with patch.object(app, "read_event", side_effect=ConnectionRefusedError):
                with self.assertRaises(ConnectionRefusedError):
                    self.invoke()
                self.assertEqual(status.read_text().strip(), app.FAILURE)
                (self.work / "WATCHING.txt").write_text("previous")
                status.write_text("still watching")
                with self.assertRaises(ConnectionRefusedError):
                    self.invoke()
                self.assertEqual(status.read_text(), "still watching")

    def test_watch_pins_event_and_publishes_only_changed_cues(self):
        self.job(wwise, watch=True)
        marker = self.work / "WATCHING.txt"
        states = []

        def tick(_):
            states.append(self.back.stat().st_ino)
            if len(states) == 2:
                self.ww.nodes[guid(3)]["Volume"] = -10
            if len(states) >= 3:
                marker.unlink()

        with patch.object(kit.time, "sleep", tick):
            self.invoke()
        self.assertEqual(states[0], states[1])
        self.assertNotEqual(states[1], states[2])
        self.assertAlmostEqual(json.loads(self.back.read_bytes())["layers"][0]["volume"], 10 ** (-10 / 20))
        self.assertFalse(marker.exists())

    def test_watch_stops_if_the_original_target_is_replaced(self):
        self.job(wwise, watch=True)

        def replace(_):
            self.ww.nodes[guid(2)]["Target"] = ref(4)

        with patch.object(kit.time, "sleep", replace):
            with self.assertRaisesRegex(kit.Problem, "target changed"):
                self.invoke()
        self.assertFalse((self.work / "WATCHING.txt").exists())
        self.assertEqual(len(json.loads(self.back.read_bytes())["layers"][0]["sounds"]), 2)

    def test_watch_ends_once_studio_stops_writing_its_mark(self):
        for app in (fmod, wwise):
            self.job(app, watch=True)
            mark = self.folder / ".studio-open"
            mark.write_text("open")
            now = [1000.0]
            ticks = []

            def tick(_):
                ticks.append(now[0])
                now[0] += 3000
                if len(ticks) <= 3:
                    os.utime(mark, (len(ticks), len(ticks)))
                self.assertLess(len(ticks), 10)

            with patch.object(kit.time, "sleep", tick), patch.object(kit.time, "monotonic", lambda: now[0]), \
                    self.assertRaisesRegex(kit.Problem, "Studio closed"):
                self.invoke()
            self.assertEqual(len(ticks), 5)
            self.assertFalse((self.work / "WATCHING.txt").exists())
            self.assertIn("Studio closed", (self.work / "Status.txt").read_text())

    def test_bounds_collisions_and_bad_protocol_responses(self):
        for raw in (b'{"a":1,"a":2}', b'{"a":NaN}', b" " * (kit.LIMIT + 1)):
            with self.assertRaises(kit.Problem):
                kit.parse(raw)
        with self.assertRaises(kit.Problem):
            kit.music(120, 4, 0, [("A-B", 0), ("A B", 1)])
        bindings = kit.Bindings({})
        bindings.sound("a/left.wav")
        with self.assertRaises(kit.Problem):
            bindings.sound("b/left.wav")
        self.ww.status = 302
        self.job(wwise)
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.assertFalse(self.back.exists())
        self.assertEqual(self.ww.writes, [])

    def test_unsupported_or_ambiguous_source_is_never_published(self):
        self.ww.nodes[guid(2)]["ActionType"] = 2
        self.job(wwise)
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.assertFalse(self.back.exists())
        self.ww.nodes[guid(2)]["ActionType"] = 1
        self.job(wwise, sounds={})
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.assertFalse(self.back.exists())
        self.fm.fail = True
        self.job(fmod)
        with self.assertRaisesRegex(kit.Problem, "Script Server"):
            self.invoke()
        self.assertFalse(self.back.exists())

    def test_path_and_link_rejections_before_any_edit(self):
        job = self.job(wwise, event=self.ww.path, level_db=-8)
        job["objects"][0]["back"] = "../escape.cue"
        (self.folder / "job.json").write_text(json.dumps(job))
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.job(wwise)
        other = self.root / "outside"
        other.write_bytes(b"existing")
        self.back.symlink_to(other)
        with self.assertRaises(kit.Problem):
            self.invoke()
        self.assertEqual(other.read_bytes(), b"existing")
        self.assertEqual(self.ww.writes, [])


if __name__ == "__main__":
    unittest.main()
