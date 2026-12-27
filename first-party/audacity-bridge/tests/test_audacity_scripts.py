"""Tests for the Bridge for Audacity scripts, run against a stand-in for
Audacity and for the three calls Studio gives a script.

They check the scripts' own logic: what they ask Audacity for, the sums,
the files they fill and the messages they give. They prove nothing about
Audacity itself, which only a run in a real Audacity can. Every sound here
is made by this file.

They need Python 3 and the lupa package, which runs Lua 5.4: close enough
to Studio's own Luau for these scripts (pip install lupa). Run them from
the repository's root with:

    python3 -B -m unittest discover -s first-party/audacity-bridge/tests -p 'test_*.py'
"""
import math
import os
import random
import unittest

try:
    from lupa import lua54
except ImportError:  # pragma: no cover - the skip below says why
    lua54 = None

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(os.path.dirname(HERE), "audacity")
RATE = 1000
# What may be asked of a project the person has open: nothing that changes it.
READS_ONLY = {"GetInfo", "SelectAll", "SelectTracks", "SelectTime", "Export2"}


def db(level):
    return -120.0 if level <= 0 else max(-120.0, 20 * math.log10(level))


def peak(sound):
    return max((abs(one) for frame in sound for one in frame), default=0)


def scaled(sound, by):
    return [tuple(one * by for one in frame) for frame in sound]


def hum(seconds, level=0.5, channels=1, freq=50, lead=0.0, tail=0.0):
    """A hum of whole waves, with silence before and after it."""
    middle = [(level * math.sin(2 * math.pi * freq * at / RATE),) * channels
              for at in range(round(seconds * RATE))]
    quiet = lambda length: [(0.0,) * channels] * round(length * RATE)
    return quiet(lead) + middle + quiet(tail)


class Track:
    def __init__(self, name, channels, sound=(), start=0.0, **told):
        self.name, self.channels, self.sound = name, channels, list(sound)
        # The silence before its one clip.
        self.sound[:0] = [(0.0,) * channels] * round(start * RATE)
        self.start = round(start * RATE)
        self.told = dict({"mute": 0, "solo": 0, "kind": "wave"}, **told)


class Audacity:
    """What the scripts use of Audacity, on tracks of one clip each."""

    def __init__(self, files, tracks=(), only=None):
        self.files, self.tracks, self.only = files, list(tracks), only
        self.asked, self.chosen, self.time, self.cut = [], [], (0, 0), []

    def send(self, command, values, file):
        self.asked.append((command, values))
        assert self.only is None or command in self.only, command + " changes a person's project"
        return getattr(self, command)(file, **values)

    def longest(self):
        return max((len(track.sound) for track in self.tracks), default=0)

    def SelectAll(self, _):
        self.chosen, self.time = list(self.tracks), (0, self.longest())

    def SelectTracks(self, _, Track, TrackCount, Mode):
        assert Mode == "Set" and Track + TrackCount <= len(self.tracks)
        self.chosen = self.tracks[Track:Track + TrackCount]

    def SelectTime(self, _, Start, End, RelativeTo):
        assert RelativeTo == "ProjectStart" and 0 <= Start <= End
        self.time = round(Start * RATE), round(End * RATE)

    def RemoveTracks(self, _):
        self.tracks = [one for one in self.tracks if one not in self.chosen]

    def SetProject(self, _, Rate):
        assert Rate == RATE

    def added(self, track):
        self.tracks.append(track)
        self.chosen = [track]

    def NewMonoTrack(self, _):
        self.added(Track("Audio", 1))

    def NewStereoTrack(self, _):
        self.added(Track("Audio", 2))

    def Import2(self, file):
        assert self.tracks, "Audacity asks a question when the project is empty"
        sound = self.files[file]
        self.added(Track(file, len(sound[0]), sound))

    def GetInfo(self, _, Type, Format):
        assert Format == "JSON"
        if Type == "Clips":
            return [{"track": at, "start": one.start / RATE, "end": len(one.sound) / RATE}
                    for at, one in enumerate(self.tracks)]
        # The real one gives a time in six digits, so one in a long project
        # is rounded. Three do the same here for a short one.
        return [dict(one.told, name=one.name, channels=one.channels, start=one.start / RATE,
                     end=float("%.3g" % (len(one.sound) / RATE))) for one in self.tracks]

    def Export2(self, file, NumChannels):
        solo = any(one.told["solo"] for one in self.tracks)
        heard = [one for one in self.chosen if one.told["solo"] or not (solo or one.told["mute"])]
        # The real one ends where the last of the chosen tracks does.
        end = min(self.time[1], max((len(one.sound) for one in heard), default=0))
        mixed = [[0.0] * NumChannels for _ in range(end)]
        for track in heard:
            for at, frame in enumerate(track.sound[:end]):
                for side in range(NumChannels):
                    mixed[at][side] += frame[side % track.channels]
        self.files[file] = [tuple(max(-1.0, min(1.0, one)) for one in frame) for frame in mixed]

    def Cut(self, _):
        start, end = self.time
        self.cut = self.chosen[0].sound[start:end]
        self.Delete(_)

    def Delete(self, _):
        start, end = self.time
        for track in self.chosen:
            del track.sound[start:end]
        self.time = start, start

    def Paste(self, _):
        track = self.chosen[0]
        assert len(self.cut[0]) == track.channels
        track.sound[self.time[0]:self.time[0]] = self.cut

    def shaped(self, track, curve):
        start, end = self.time
        for at in range(start, min(end, len(track.sound))):
            by = curve((at - start) / (end - start))
            track.sound[at] = tuple(one * by for one in track.sound[at])

    def FadeIn(self, _):
        for track in self.chosen:
            self.shaped(track, lambda at: at)

    def FadeOut(self, _):
        for track in self.chosen:
            self.shaped(track, lambda at: 1 - at)

    def CrossfadeTracks(self, _, type, direction):
        assert direction == "InOut" and len(self.chosen) == 2
        bend = {"ConstantGain": 1, "ConstantPower1": 0.5}[type]
        self.shaped(self.chosen[0], lambda at: at ** bend)
        self.shaped(self.chosen[1], lambda at: (1 - at) ** bend)

    def level(self, by):
        for track in self.chosen:
            track.sound = scaled(track.sound, by)

    def Normalize(self, _, PeakLevel, ApplyVolume, RemoveDcOffset, StereoIndependent):
        assert ApplyVolume and not RemoveDcOffset and not StereoIndependent
        # Each track by itself, as the real one does.
        for track in self.chosen:
            track.sound = scaled(track.sound, 10 ** (PeakLevel / 20) / peak(track.sound))

    def LoudnessNormalization(self, _, LUFSLevel, NormalizeTo, StereoIndependent, DualMono):
        assert NormalizeTo == 0 and DualMono and not StereoIndependent
        ones = [one for frame in self.chosen[0].sound for one in frame]
        power = math.sqrt(sum(one * one for one in ones) / len(ones))
        assert db(power) > -55, "the real one fails on a sound this quiet"
        self.level(10 ** (LUFSLevel / 20) / power)

    def Amplify(self, _, Ratio, AllowClipping):
        assert AllowClipping
        self.level(Ratio)

    def ChangePitch(self, _, Percentage, SBSMS):
        # The real one can raise a sound's peaks a little.
        self.level(1.1)

    def ChangeSpeedAndPitch(self, _, Percentage):
        by = 1 + Percentage / 100
        for track in self.chosen:
            long = round(len(track.sound) / by)
            track.sound = [track.sound[min(int(at * by), len(track.sound) - 1)] for at in range(long)]


@unittest.skipUnless(lua54, "needs the lupa package (pip install lupa) to run the scripts in Lua 5.4")
class Scripts(unittest.TestCase):
    def run_job(self, script, tool, arguments, sounds, tracks=(), only=None):
        """What the script returns for `sounds`, each a sound by its id."""
        self.files = {"out/%s.wav" % asset: list(sound) for asset, sound in sounds.items()}
        self.app = Audacity(self.files, tracks, only)
        self.lua = lua54.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute("function table.clone(t) local n = {} "
                         "for k, v in pairs(t) do n[k] = v end return n end")
        self.lua.globals().studio = self.lua.table_from(
            {"send": self.send, "measure": self.measure, "lengthen": self.lengthen})
        with open(os.path.join(SCRIPTS, script + ".luau"), encoding="utf-8") as file:
            self.lua.execute(file.read())
        objects = [{"asset": asset, "name": asset.title(), "kind": "sound",
                    "file": "out/%s.wav" % asset, "back": "back/%s.wav" % asset, "rate": RATE,
                    "channels": len(sound[0]) if sound else 1, "seconds": len(sound) / RATE}
                   for asset, sound in sounds.items()]
        made = self.lua.globals().run(self.lua.table_from(
            {"tool": tool, "arguments": arguments, "objects": objects}, recursive=True))
        return dict(made.items())

    def hidden(self, tool, arguments, sounds):
        return self.run_job("sounds", tool, arguments, sounds)

    def open_project(self, tool, arguments, sounds, tracks):
        return self.run_job("project", tool, arguments, sounds, tracks, READS_ONLY)

    def send(self, told):
        answer = self.app.send(told.command, dict(told["with"].items()), told.file)
        return self.lua.table_from({"answer": answer}, recursive=True)

    def measure(self, told):
        sound = self.files[told.file]
        found = {"seconds": len(sound) / RATE, "rate": RATE, "peak": db(peak(sound)),
                 "channels": len(sound[0]) if sound else 1}
        if told.below is not None:
            loud = [at for at, one in enumerate(sound) if db(peak([one])) > told.below]
            if loud:
                found.update(starts=loud[0] / RATE, ends=(loud[-1] + 1) / RATE)
        return self.lua.table_from(found)

    def lengthen(self, told):
        assert told.file.startswith("back/")
        sound = self.files[told.file]
        more = round(told.seconds * RATE) - len(sound)
        sound += [(0.0,) * len(sound[0])] * max(0, more)
        return self.measure(self.lua.table_from({"file": told.file}))

    def back(self, asset):
        return self.files["back/%s.wav" % asset]

    def refused(self, words, made):
        self.assertIn(words, made.get("problem", ""), made)

    def test_silence_is_trimmed_and_the_cuts_fade(self):
        sounds = {"hit": hum(1, lead=0.5, tail=0.7), "whole": hum(0.5, freq=60)}
        sounds["whole"][0] = sounds["whole"][-1] = (0.4,)
        said = self.hidden("trim_sound", {"pad": 0.1, "fade": 0.05}, sounds)["says"]
        self.assertIn("Hit: kept 0.40 s to 1.60 s of 2.20 s.", said)
        self.assertIn("Whole had nothing to trim.", said)
        self.assertAlmostEqual(len(self.back("hit")), 1200, delta=1)
        self.assertNotIn("back/whole.wav", self.files)

        self.hidden("trim_sound", {"start": 0.25, "end": 0.75, "fade": 0.1}, {"hit": hum(1)})
        cut = self.back("hit")
        self.assertEqual((len(cut), cut[0], cut[200:300]), (500, (0.0,), hum(1)[450:550]))
        self.assertLess(peak(cut[-5:]), 0.03)

    def test_a_trim_that_would_leave_nothing_is_refused(self):
        self.refused("Hit is quieter than -50 dB all through",
                     self.hidden("trim_sound", {}, {"hit": hum(1, level=0.001)}))
        self.refused("Choose a start and an end inside it",
                     self.hidden("trim_sound", {"start": 2}, {"hit": hum(1)}))
        self.refused("for one sound at a time",
                     self.hidden("trim_sound", {"start": 0.1}, {"hit": hum(1), "two": hum(1)}))
        self.assertEqual(self.app.asked, [])

    def test_sounds_come_to_one_level(self):
        sounds = {"soft": hum(1, level=0.1), "loud": hum(1, level=0.9, channels=2)}
        said = self.hidden("normalise_sound", {"level": -6}, sounds)["says"]
        self.assertIn("Soft: peak now -6.0 dB, was -20.0 dB.", said)
        for asset, channels in (("soft", 1), ("loud", 2)):
            self.assertAlmostEqual(db(peak(self.back(asset))), -6, 2)
            self.assertEqual(len(self.back(asset)[0]), channels)

        sounds["faint"] = hum(1, level=0.001)
        self.hidden("normalise_sound", {"to": "loudness", "level": -18}, sounds)
        for asset in ("soft", "faint"):
            self.assertAlmostEqual(db(peak(self.back(asset))), -18 + db(math.sqrt(2)), 1)
        said = self.hidden("normalise_sound", {"to": "loudness", "level": -5},
                           {"spike": hum(1, level=0.1) + [(0.9,)]})["says"]
        self.assertIn("held at -1 dB peak", said)
        self.assertAlmostEqual(db(peak(self.back("spike"))), -1, 2)
        self.refused("is silent", self.hidden("normalise_sound", {}, {"soft": hum(1, level=0)}))
        self.refused("too short to measure", self.hidden(
            "normalise_sound", {"to": "loudness"}, {"soft": hum(0.2)}))

    def test_a_loop_goes_on_from_its_own_end(self):
        rng = random.Random(5)
        wind = [(rng.uniform(-0.3, 0.3),) * 2 for _ in range(2000)]
        for kind in ("changing", "steady"):
            said = self.hidden("make_loop", {"crossfade": 0.4, "kind": kind}, {"wind": wind})
            self.assertIn("Wind loops every 1.60 s, with 0.4 s blended.", said["says"])
            loop = self.back("wind")
            self.assertEqual(len(loop), 1600)
            # Its first moment is the one that came after its last.
            self.assertAlmostEqual(loop[0][0], wind[1600][0])
            self.assertEqual(loop[-1], wind[1599])
            self.assertEqual(loop[500:600], wind[500:600])
        # What is alike all through keeps its level where it blends.
        self.hidden("make_loop", {"crossfade": 0.2, "kind": "steady"}, {"hum": hum(1)})
        for made, was in zip(self.back("hum"), hum(1)):
            self.assertAlmostEqual(made[0], was[0])
        said = self.hidden("make_loop", {"crossfade": 0.3}, {"hum": hum(1, level=0.95)})["says"]
        self.assertIn("turned down so the blend doesn't clip", said)
        loop = self.back("hum")
        self.assertAlmostEqual(db(peak(loop)), -0.1, 2)
        # The blend went down as much as the rest, so its start still goes
        # on from its end. Both are at the top of a wave here.
        both = math.sqrt(5 / 300) + math.sqrt(295 / 300)
        self.assertAlmostEqual(loop[5][0] / loop[505][0], both, 5)
        self.refused("its crossfade can be at most 0.333 s",
                     self.hidden("make_loop", {"crossfade": 0.5}, {"hum": hum(1)}))

    def test_variations_spread_both_ways_and_leave_the_sound_alone(self):
        sounds = {"step": hum(1), "a": hum(0.2), "b": hum(0.2), "c": hum(0.2), "d": hum(0.2)}
        asked = {"asset": "step", "assets": ["a", "b", "c", "d"], "pitch": 3, "speed": 10,
                 "volume": 2}
        said = self.hidden("make_variations", asked, sounds)["says"]
        self.assertIn("Made 4 variations of Step.", said)
        self.assertNotIn("back/step.wav", self.files)
        pitches = [round(12 * math.log2(1 + told["Percentage"] / 100), 3)
                   for name, told in self.app.asked if name == "ChangePitch"]
        self.assertEqual(pitches, [1.5, -1.5, 3, -3])
        self.assertEqual([len(self.back(asset)) for asset in "abcd"], [1053, 909, 1111, 952])
        self.assertIn("A: pitch +1.5 semitones, speed -5%, volume +2.0 dB.", said)

        said = self.hidden("make_variations", {
            "asset": "step", "assets": ["a"], "pitch": 0, "volume": 6},
            {"step": hum(1, level=0.9), "a": hum(1)})["says"]
        self.assertIn("A: volume +6.0 dB, then turned down so it doesn't clip.", said)
        self.assertNotIn("pitch", said)

        # As loud as they come and turned up the most, it is turned down
        # whole, with no top cut off on the way.
        loud = hum(1, level=0.99)
        self.hidden("make_variations", {"asset": "step", "assets": ["a"], "volume": 12},
                    {"step": loud, "a": hum(1)})
        by = 10 ** (-0.1 / 20) / peak(loud)
        for made, was in zip(self.back("a"), loud):
            self.assertAlmostEqual(made[0], was[0] * by, 6)

    def test_variations_need_copies_to_fill(self):
        two = {"step": hum(1), "a": hum(1)}
        ask = lambda **more: self.hidden("make_variations", dict({"asset": "step"}, **more), two)
        self.refused("never the sound you start from", ask(assets=["step"]))
        self.refused("List each copy in assets once", ask(assets=["a", "a"]))
        self.refused("Name from 1 to 15 sounds", ask())
        self.refused("Choose some change", ask(assets=["a"], pitch=0, volume=0))
        self.refused("Name the sound to vary", ask(asset="gone", assets=["a"]))
        self.assertEqual(self.app.asked, [])

    def test_the_hidden_jobs_have_their_limits(self):
        self.refused("Choose a sound first", self.hidden("trim_sound", {}, {}))
        many = {"s%d" % at: hum(0.1) for at in range(17)}
        self.refused("at most 16 sounds", self.hidden("trim_sound", {}, many))
        self.refused("no job called that", self.hidden("render_stems", {}, {"hit": hum(1)}))
        self.refused("has 6 channels", self.hidden("normalise_sound", {},
                                                   {"hit": hum(0.1, channels=6)}))

    def test_the_open_projects_mix_comes_back(self):
        tracks = [Track("Theme", 1, hum(1, level=0.2), 0.5), Track("Drums", 2, hum(2, 0.3, 2))]
        said = self.open_project("bring_from_audacity", {}, {"theme": hum(1)}, tracks)["says"]
        self.assertIn("Brought Theme back from Audacity: 2.00 s, stereo", said)
        mix = self.back("theme")
        self.assertEqual(mix[:500], hum(2, 0.3, 2)[:500])
        self.assertAlmostEqual(peak(mix[500:1500]), 0.5)

        self.refused('no track named "other"', self.open_project(
            "bring_from_audacity", {}, {"other": hum(1)}, tracks))
        self.assertNotIn("in front", said)
        any_project = self.open_project(
            "bring_from_audacity", {"any_project": True}, {"other": hum(1)}, tracks)
        self.assertIn('with the tracks "Theme", "Drums": check', any_project["says"])
        many = [Track("é" * 50 + "\n", 1, hum(1))] + [Track("Part", 1, hum(1)) for _ in range(6)]
        any_project = self.open_project(
            "bring_from_audacity", {"any_project": True}, {"other": hum(1)}, many)
        self.assertIn('"%s..."' % ("é" * 40), any_project["says"])
        self.assertIn('"Part" and 1 more: check', any_project["says"])
        self.refused("no sound in it", self.open_project(
            "bring_from_audacity", {}, {"theme": hum(1)}, [Track("Names", 1, kind="label")]))
        tracks[0].told["mute"] = tracks[1].told["mute"] = 1
        self.refused("is silent", self.open_project(
            "bring_from_audacity", {}, {"theme": hum(1)}, tracks))

    def test_a_projects_end_is_kept_when_audacity_rounds_its_time(self):
        for long in (3454, 3456):
            theme = [(0.2,)] * (long - 1) + [(0.7,)]
            tracks = [Track("theme", 1, theme), Track("Drums", 1, hum(1))]
            self.open_project("bring_from_audacity", {}, {"theme": hum(1)}, tracks)
            self.assertEqual((len(self.back("theme")), self.back("theme")[-1]), (long, (0.7,)))
            self.open_project("render_stems", {"assets": ["a", "b"], "tracks": ["theme", "drums"]},
                              {"a": hum(0.1), "b": hum(0.1)}, tracks)
            self.assertEqual(self.back("a")[long - 1], (0.7,))
            self.assertEqual(len(self.back("a")), len(self.back("b")))

    def test_stems_are_as_long_as_each_other(self):
        tracks = [Track("Names", 1, kind="label"), Track("Drums", 1, hum(1)),
                  Track(" Bass ", 2, hum(1, 0.4, 2), 2)]
        sounds = {"a": hum(0.1), "b": hum(0.1)}
        ask = {"assets": ["a", "b"], "tracks": ["bass", "drums"]}
        said = self.open_project("render_stems", ask, sounds, tracks)["says"]
        self.assertIn("Rendered 2 stems, each 3.00 s long.", said)
        self.assertEqual(self.back("a"), hum(1, 0.4, 2, lead=2))
        self.assertEqual(self.back("b"), hum(1, tail=2))

        self.refused('no track named "strings"', self.open_project(
            "render_stems", dict(ask, tracks=["bass", "strings"]), sounds, tracks))
        self.refused("one Audacity track name for each sound", self.open_project(
            "render_stems", dict(ask, tracks=["bass"]), sounds, tracks))
        self.refused("List each sound in assets once", self.open_project(
            "render_stems", dict(ask, assets=["a", "a"]), sounds, tracks))
        self.refused("more than one track named", self.open_project(
            "render_stems", ask, sounds, tracks + [Track("drums", 1, hum(1))]))
        tracks[1].told["mute"] = 1
        self.refused("is muted", self.open_project("render_stems", ask, sounds, tracks))
        tracks[1].told.update(mute=0, solo=1)
        self.refused("is on Solo", self.open_project("render_stems", ask, sounds, tracks))


if __name__ == "__main__":
    unittest.main()
