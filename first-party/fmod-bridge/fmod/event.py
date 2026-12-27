"""Live FMOD Studio 2.03 events via the documented scripting terminal.

https://www.fmod.com/docs/2.03/studio/scripting-api-reference.html
Only two fixed programs are sent. Event paths are JSON strings.
"""

import json
from pathlib import Path
import socket
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cue_job import Bindings, CHANGED, LIMIT, Problem, Reading, check, follow, gain, label, main, music, number, parse

FAILURE = ("Open an FMOD Studio project, enable its Script Server on port 3663, restart "
           "FMOD Studio and select a supported event. Check the live level before retrying an edit.")

# Keep the terminal expression on one line and compatible with Studio's script engine.
LOOKUP = """
function selected() {
    if (request.path) return studio.project.lookup(request.path);
    var chosen = studio.window.browserSelection();
    if (chosen.length == 1) return chosen[0];
}
var event = selected();
if (!event || event.entity != 'Event') throw Error('event');
var master = event.masterTrack.mixerGroup;
"""
READ = """
function many(items, limit) {
    if (!items) return [];
    if (items.length > limit) throw Error('size');
    return items;
}
function value(v, fallback) { return v == null ? fallback : v; }
function param(p) {
    if (!p || p.entity == 'Timeline') throw Error('parameter');
    return (p.presetOwner || p.preset || p).name;
}
function sample(s) {
    if (s.entity != 'SingleSound' || !s.audioFile) throw Error('source');
    return {source:s.audioFile.getAssetPath(), db:s.volume, pitch:s.pitch, weight:s.weight};
}
function curves(group) {
    var result = [];
    many(group.automators, 16).forEach(function(a) {
        many(a.automationCurves, 8).forEach(function(c) {
            var points = many(c.automationPoints, 16).map(function(p) {return [p.position, p.value];});
            result.push({param:param(c.parameter), property:a.name || a.propertyName, points:points});
        });
    });
    return result;
}
var layers = [];
many(event.groupTracks, 64).forEach(function(track) {
    var bus = track.mixerGroup;
    many(track.modules, 8).forEach(function(s) {
        if (layers.length >= 8) throw Error('layers');
        var multi = s.entity == 'MultiSound';
        var layer = {db:bus.volume, pitch:bus.pitch, delay:value(s.start, 0),
                     sounds:multi ? many(s.sounds, 32).map(sample) : [sample(s)],
                     mode:multi ? value(s.playlistMode, 0) : 1, curves:curves(bus)};
        if (multi) {layer.setDb = s.volume; layer.setPitch = s.pitch;}
        layer.conditions = many(s.parameterConditions, 8).map(function(c) {
            return {param:param(c.parameter), min:c.minimum, max:c.maximum};
        });
        if (s.parameter && s.parameter.entity != 'Timeline' && s.parameter.entity != 'ActionSheet') {
            layer.conditions.push({param:param(s.parameter), min:s.start, max:s.start + s.length});
            layer.delay = 0;
        }
        layers.push(layer);
    });
});
var marks = [], beats = [];
many(event.timeline && event.timeline.markers, 128).forEach(function(m) {
    if (m.entity == 'TempoMarker') beats.push({tempo:m.tempo, top:m.timeSignatureUpper,
                                               bottom:m.timeSignatureLower, start:m.position});
    if (m.entity == 'NamedMarker') marks.push([m.name, m.position]);
});
return {project:studio.project.filePath, path:event.getPath(), eventId:event.id, target:master.id, db:master.volume,
        layers:layers, marks:marks, beats:beats};
"""
EDIT = """
if (studio.project.filePath !== request.project || event.id != request.eventId || event.getPath() != request.path ||
    master.id != request.target || master.volume != request.previous) throw Error('changed');
master.volume = request.level;
return {db:master.volume};
"""


def command(program, request):
    # ASCII escapes also quote Unicode line separators. No user input becomes a member name.
    body = " ".join((LOOKUP + program).split())
    data = json.dumps(request, ensure_ascii=True, allow_nan=False)
    return ('"CUE_RESULT=" + JSON.stringify((function(request){' + body + '})(' + data + '))\n').encode()


def terminal(program, request):
    deadline = time.monotonic() + 8
    with socket.create_connection(("127.0.0.1", 3663), timeout=3) as client:
        client.sendall(command(program, request))
        buffer, total = b"", 0
        while total <= LIMIT:
            remaining = deadline - time.monotonic()
            check(remaining > 0, FAILURE)
            client.settimeout(remaining)
            chunk = client.recv(16384)
            check(chunk, FAILURE)
            total += len(chunk)
            buffer += chunk
            while b"\0" in buffer:
                line, buffer = buffer.split(b"\0", 1)
                line = line.strip()
                check(not line.startswith(b"error("), FAILURE)
                head = b"out(): CUE_RESULT="
                if line.startswith(head):
                    return parse(line[len(head):])
        raise Problem(FAILURE)


def pitch(value):
    return number(2 ** (number(value, -120, 120) / 12), 0.01, 20)


def layer(raw, bindings):
    mode = raw["mode"]
    check(type(mode) is int and mode in (0, 1, 2), "Use a shuffle, random or sequential playlist.")
    choices = [dict(sound=bindings.sound(item["source"]), volume=gain(item.get("db", 0)),
                    speed=pitch(item.get("pitch", 0)), weight=number(item.get("weight", 1), 0, 100))
               for item in raw["sounds"]]
    group = dict(sounds=choices, pick=("shuffle", "random", "in_turn")[mode],
                 volume=gain(number(raw["db"]) + number(raw.get("setDb", 0))),
                 speed=pitch(number(raw.get("pitch", 0)) + number(raw.get("setPitch", 0))),
                 delay=number(raw["delay"], 0, 2))
    for condition in raw["conditions"]:
        dial = bindings.dial(condition["param"])
        when = group.setdefault("when", {})
        check(dial not in when)
        low = number(condition["min"])
        when[dial] = [low, number(condition["max"], low)]
    for curve in raw["curves"]:
        prop = curve["property"].lower()
        check(prop in ("volume", "pitch"), "Use only volume and pitch automation on the track.")
        dial = bindings.dial(curve["param"])
        follow(group, dial, "volume" if prop == "volume" else "speed",
               curve["points"], gain if prop == "volume" else pitch)
    return group


def read_event(path, bindings: Bindings):
    check(path is None or path.startswith("event:/"), "Use an FMOD Studio path beginning with event:/.")
    raw = terminal(READ, {"path": path})
    check(label(raw["path"], 256).startswith("event:/"))
    cue = dict(imported=raw["path"], volume=gain(raw["db"]),
               layers=[layer(group, bindings) for group in raw["layers"]])
    if raw["beats"]:
        check(len(raw["beats"]) == 1, "Use one tempo marker per music event.")
        beat = raw["beats"][0]
        check(beat.get("bottom", 4) == 4, "Use a quarter-note beat for music timing.")
        cue["music"] = music(beat["tempo"], beat.get("top", 4), beat["start"], raw["marks"])
    else:
        check(not raw["marks"], "Add one tempo marker to import named music markers.")
    return Reading(cue, label(raw["eventId"]), label(raw["target"]), raw["db"], raw["project"],
                   "the event's master track")


def edit(view, level):
    reply = terminal(EDIT, dict(project=view.project, path=view.cue["imported"], eventId=view.event_id, target=view.target,
                                previous=view.level, level=level))
    check(abs(number(reply["db"]) - level) < 0.001, CHANGED)


if __name__ == "__main__":
    main("fmod", sys.modules[__name__])
