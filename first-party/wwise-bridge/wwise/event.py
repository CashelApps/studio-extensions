"""Read a Wwise event via the local Wwise Authoring API (WAAPI).

See the Wwise SDK sections HTTP POST, Querying the Wwise Project and
Wwise Objects Reference. Use structured lookups with no query text.
"""

from http.client import HTTPConnection
from pathlib import Path
import re
import socket
import sys
from threading import Timer
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cue_job import CHANGED, LIMIT, Reading, check, encoded, follow, gain, label, main, music, number, parse

FAILURE = ("Open a project and enable Wwise Authoring API on HTTP port 8090. "
           "Select a supported event. Check the live level before retrying an edit.")
PLAY = "Use one to eight Play actions targeting sounds, containers or a music segment."


def guid(value):
    check(isinstance(value, str) and re.fullmatch(
        r"\{[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}\}", value))
    return value


def single(rows):
    check(len(rows) == 1, "Select exactly one event or supply its full Wwise path.")
    return rows[0]


def interrupt(sock):
    try:
        sock.shutdown(socket.SHUT_RDWR)
    except OSError:
        pass  # The response already closed the connection.


class Project:
    """One bounded reading. Never use the system HTTP proxy or follow redirects."""

    def __init__(self):
        self.deadline = time.monotonic() + 25
        self.calls = 0
        self.bytes = 0

    def call(self, uri, args, fields=()):
        self.calls += 1
        remaining = self.deadline - time.monotonic()
        check(self.calls <= 128 and remaining > 0, "Use a smaller Wwise event.")
        body = encoded(dict(uri="ak.wwise." + uri, args=args, options={"return": list(fields)} if fields else {}))
        deadline = min(self.deadline, time.monotonic() + 4)
        connection = HTTPConnection("127.0.0.1", 8090, timeout=min(4, remaining))
        try:
            connection.request("POST", "/waapi", body, {"Content-Type": "application/json"})
            # An inactivity timeout alone lets a slow sender hold the watch
            # indefinitely. Interrupt even a partial status line or header.
            remaining = deadline - time.monotonic()
            check(remaining > 0, FAILURE)
            timer = Timer(remaining, interrupt, args=(connection.sock,))
            timer.start()
            try:
                with connection.getresponse() as response:
                    check(response.status == 200, FAILURE)
                    data = response.read(LIMIT + 1)
                    check(time.monotonic() < deadline, FAILURE)
            finally:
                timer.cancel()
                timer.join()
            self.bytes += len(data)
            check(self.bytes <= 4 * LIMIT)
            result = parse(data)
            check("error" not in result, FAILURE)
            return result
        finally:
            connection.close()

    def get(self, source, *fields, children=False):
        arguments = {"from": source}
        if children:
            arguments["transform"] = [{"select": ["children"]}]
        rows = self.call("core.object.get", arguments, ("id", "type", "name") + fields)["return"]
        check(isinstance(rows, list) and len(rows) <= 128)
        for obj in rows:
            guid(obj["id"])
        return rows

    def references(self, refs, *fields):
        if not refs:
            return []
        check(len(refs) <= 128)
        ids = [guid(ref["id"]) for ref in refs]
        rows = self.get({"id": list(dict.fromkeys(ids))}, *fields)
        by_id = {row["id"]: row for row in rows}
        check(len(rows) == len(by_id) and set(ids) == by_id.keys(), CHANGED)
        return [by_id[i] for i in ids]

    def children(self, obj, *fields):
        return self.get({"id": [guid(obj["id"])]}, *fields, children=True)

    def location(self):
        return self.call("core.getProjectInfo", {})["path"]

    def event(self, path):
        if path is None:
            event = single(self.call("ui.getSelectedObjects", {}, ("id", "type", "path"))["objects"])
        else:
            check(path.startswith("\\Events\\"), "Use the full path under Events in Wwise.")
            event = single(self.get({"path": [path]}, "path"))
            check(event["path"] == path, CHANGED)
        check(event["type"] == "Event" and label(event["path"], 256).startswith("\\Events\\"), PLAY)
        actions = self.children(event, "@ActionType", "@Target", "@Delay")
        check(1 <= len(actions) <= 8 and all(a["type"] == "Action" and a["@ActionType"] == 1 for a in actions), PLAY)
        targets = self.references([a["@Target"] for a in actions], "@Volume")
        return event, actions, targets

    def automate(self, obj, layer, bindings):
        curves = self.references(obj.get("@RTPC", []), "@PropertyName", "@ControlInput", "@Curve")
        for curve in curves:
            parameter = single(self.references([curve["@ControlInput"]]))
            check(parameter["type"] == "GameParameter", "Use a Game Parameter for the curve input.")
            dial = bindings.dial(parameter["name"])
            points = single(self.references([curve["@Curve"]], "points"))["points"]
            check(all(p["shape"] == "Linear" for p in points[:-1]), "Use straight segments for Wwise curves.")
            prop = curve["@PropertyName"]
            check(prop in ("Volume", "Pitch"), "Use only Volume and Pitch curves on the Play target.")
            follow(layer, dial, "volume" if prop == "Volume" else "speed",
                   [(p["x"], p["y"]) for p in points], gain if prop == "Volume" else pitch)

    def children_of_set(self, obj):
        fields = ("originalRelativeFilePath", "@Volume", "@Pitch", "@Weight", "@RTPC", "@InitialDelay")
        if obj["type"] == "RandomSequenceContainer" and obj["@RandomOrSequence"] == 0:
            children = self.references(obj["@Playlist"], *fields)
        else:
            children = self.children(obj, *fields)
        check(children and all(o["type"] == "Sound" for o in children),
              "Use direct Sound children in a random, sequence or blend container.")
        return children

    def segment(self, obj, bindings):
        check(obj["TimeSignatureLower"] == 4 and obj["@PlaybackSpeed"] == 1,
              "Use a quarter-note beat and normal playback speed in the segment.")
        first_beat = 0
        marks = []
        for cue in self.references(obj["@Cues"], "@TimeMs", "@CueType"):
            position = number(cue["@TimeMs"], 0, 3600000) / 1000
            if cue["@CueType"] == 0:
                first_beat = position
            elif cue["@CueType"] == 2:
                marks.append((cue["name"], position))
        timing = music(obj["Tempo"], obj["TimeSignatureUpper"], first_beat, marks)
        layers = []
        for track in self.children(obj, "@Volume", "@MusicTrackType", "@RTPC"):
            check(track["type"] == "MusicTrack" and track["@MusicTrackType"] == 0,
                  "Use normal music tracks with one full-length stem each.")
            source = single(self.children(track, "originalRelativeFilePath"))
            check(source["type"] == "AudioFileSource")
            group = dict(sounds=[dict(sound=bindings.sound(source["originalRelativeFilePath"]))],
                         volume=gain(track["@Volume"]))
            self.automate(track, group, bindings)
            layers.append(group)
        return layers, timing

    def layers(self, target, bindings):
        kind = target["type"]
        fields = ["@RTPC", "@Volume"]
        if kind == "MusicSegment":
            fields += ["Tempo", "TimeSignatureUpper", "TimeSignatureLower", "@Cues", "@PlaybackSpeed"]
        elif kind in ("Sound", "RandomSequenceContainer", "BlendContainer"):
            fields += ["@Pitch", "@InitialDelay"]
            if kind == "RandomSequenceContainer":
                fields += ["@RandomOrSequence", "@NormalOrShuffle", "@RandomAvoidRepeating",
                           "@RandomAvoidRepeatingCount", "@Playlist", "@PlayMechanismStepOrContinuous"]
            if kind == "Sound":
                fields.append("originalRelativeFilePath")
        else:
            check(False, PLAY)
        obj = single(self.references([target], *fields))
        check(obj["type"] == kind and obj["@Volume"] == target["@Volume"], CHANGED)
        timing = None
        if kind == "MusicSegment":
            layers, timing = self.segment(obj, bindings)
        elif kind == "Sound":
            layers = [dict(sounds=[dict(sound=bindings.sound(obj["originalRelativeFilePath"]))])]
        elif kind == "BlendContainer":
            layers = []
            for child in self.children_of_set(obj):
                group = dict(sounds=[choice(child, bindings)], delay=number(child["@InitialDelay"], 0, 2))
                self.automate(child, group, bindings)
                layers.append(group)
        else:
            children = self.children_of_set(obj)
            check(obj["@PlayMechanismStepOrContinuous"] == 1, "Use a step container for one choice per play.")
            check(not any(c.get("@RTPC") or c["@InitialDelay"] for c in children),
                  "Put the delay and parameter curves on the container.")
            pick = "in_turn" if obj["@RandomOrSequence"] == 0 else (
                "shuffle" if obj["@NormalOrShuffle"] == 0 else "random")
            avoid = obj["@RandomAvoidRepeatingCount"] if obj["@RandomAvoidRepeating"] else 0
            check(type(avoid) is int and 0 <= avoid <= 8)
            layers = [dict(sounds=[choice(c, bindings) for c in children], pick=pick, avoid_repeats=avoid)]
        for layer in layers:
            layer["volume"] = gain(obj["@Volume"]) * layer.get("volume", 1)
            layer["speed"] = pitch(obj.get("@Pitch", 0))
            layer["delay"] = number(obj.get("@InitialDelay", 0), 0, 2) + layer.get("delay", 0)
            self.automate(obj, layer, bindings)
        return layers, timing


def pitch(cents):
    return number(2 ** (number(cents, -4800, 4800) / 1200), 0.01, 20)


def choice(sound, bindings):
    return dict(sound=bindings.sound(sound["originalRelativeFilePath"]), volume=gain(sound["@Volume"]),
                speed=pitch(sound["@Pitch"]), weight=number(sound["@Weight"], 0, 100))


def read_event(path, bindings):
    project = Project()
    location = project.location()
    event, actions, targets = project.event(path)
    cue = dict(imported=event["path"], layers=[])
    for action, target in zip(actions, targets):
        layers, timing = project.layers(target, bindings)
        if timing:
            check("music" not in cue and not action["@Delay"], "Use one music segment starting at the event onset.")
            cue["music"] = timing
        for layer in layers:
            layer["delay"] = number(layer["delay"] + number(action["@Delay"], 0, 2), 0, 2)
            cue["layers"].append(layer)
    # A full read takes several HTTP requests. Discard it on a project change.
    check(project.location() == location, CHANGED)
    target = targets[0]
    return Reading(cue, event["id"], target["id"], target["@Volume"], location, f'{target["type"]} "{target["name"]}"')


def edit(view, level):
    project = Project()
    event, _, targets = project.event(view.cue["imported"])
    check(event["id"] == view.event_id and targets[0]["id"] == view.target
          and targets[0]["@Volume"] == view.level and project.location() == view.project, CHANGED)
    project.call("core.object.setProperty", {"object": view.target, "property": "Volume", "value": level})


if __name__ == "__main__":
    main("wwise", sys.modules[__name__])
