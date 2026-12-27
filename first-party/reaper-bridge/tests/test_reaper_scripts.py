"""Tests for the Bridge for REAPER scripts, run against a stand-in for
REAPER's ReaScript API (reaper_standin.lua, beside this file).

They check the scripts' own logic: the job checks, the sums, the files
they write and the messages they give. They prove nothing about REAPER
itself, which only a run in a real REAPER can. Every sound here is made
by this file: tones, ramps, noise and silence.

They need Python 3 and the lupa package, which runs Lua 5.4 as REAPER
does (pip install lupa). Run them from the repository's root with:

    python3 -B -m unittest discover -s first-party/reaper-bridge/tests -p 'test_*.py'
"""
import json
import math
import os
import random
import shutil
import struct
import tempfile
import time
import unittest

try:
    from lupa import lua54
except ImportError:  # pragma: no cover - the skip below says why
    lua54 = None

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.join(os.path.dirname(HERE), "reaper")
STANDIN = os.path.join(HERE, "reaper_standin.lua")
JOB_ID = "0123456789abcdef01234567"
NEEDS_LUPA = "needs the lupa package (pip install lupa) to run REAPER's Lua scripts in Lua 5.4"


def tone(seconds, rate=8000, amp=0.5, freq=440.0, channels=1, lead=0.0, tail=0.0):
    frames = []
    for n in range(int(round((lead + seconds + tail) * rate))):
        t = n / rate
        v = amp * math.sin(2 * math.pi * freq * t) if lead <= t < lead + seconds else 0.0
        frames.append(v)
    return frames, rate, channels


def noise(seconds, rate=8000, amp=0.3, seed=7):
    rng = random.Random(seed)
    return [amp * (rng.random() * 2 - 1) for _ in range(int(seconds * rate))], rate, 1


def write_wav(path, sound, bits=16, pad=True):
    """A plain PCM WAV. Python's wave module leaves out the pad byte after
    an odd data chunk, which Studio refuses, so it is added here."""
    frames, rate, channels = sound
    data = bytearray()
    for v in frames:
        i = int(round(v * (2 ** (bits - 1) - 1)))
        for _ in range(channels):
            data += i.to_bytes(bits // 8, "little", signed=True)
    width = bits // 8
    fmt = struct.pack("<HHIIHH", 1, channels, rate, rate * channels * width, channels * width, bits)
    body = b"WAVE" + b"fmt " + struct.pack("<I", len(fmt)) + fmt
    body += b"data" + struct.pack("<I", len(data)) + bytes(data)
    if pad and len(data) % 2:
        body += b"\0"
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", len(body)) + body)


def read_wav(path):
    """Channels, rate and the first channel's samples, from -1 to 1."""
    with open(path, "rb") as f:
        data = f.read()
    assert data[:4] == b"RIFF" and data[8:12] == b"WAVE"
    assert struct.unpack("<I", data[4:8])[0] + 8 == len(data)
    at, fmt, body = 12, None, None
    while at < len(data):
        cid, size = data[at:at + 4], struct.unpack("<I", data[at + 4:at + 8])[0]
        if cid == b"fmt ":
            fmt = struct.unpack("<HHIIHH", data[at + 8:at + 24])
        elif cid == b"data":
            body = data[at + 8:at + 8 + size]
        at += 8 + size + size % 2
    assert at == len(data)
    _, channels, rate, _, align, bits = fmt
    width = bits // 8
    out = []
    for n in range(len(body) // align):
        raw = body[n * align:n * align + width]
        out.append(int.from_bytes(raw, "little", signed=True) / 2 ** (bits - 1))
    return channels, rate, out


def db(x):
    return 20 * math.log10(x) if x > 0 else -999


def peak(samples):
    return max(abs(v) for v in samples)


def rms(samples):
    return math.sqrt(sum(v * v for v in samples) / len(samples))


@unittest.skipUnless(lua54, NEEDS_LUPA)
class Bridge(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="reaper-bridge-")
        self.root = os.path.join(self.base, "bridges")
        self.work = os.path.join(self.root, "work", "cashel.reaper-bridge", "game1")
        os.makedirs(self.work)
        self.env = os.environ.get("CASHEL_BRIDGE_JOB")
        self.jobs, self.window = 0, None
        self.use_job(JOB_ID)

    def use_job(self, job_id):
        """Studio hands every call a new job folder of its own."""
        self.job_id = job_id
        self.job = os.path.join(self.root, "jobs", job_id)
        os.makedirs(os.path.join(self.job, "out"))
        os.environ["CASHEL_BRIDGE_JOB"] = self.job
        self.objects = []

    def tearDown(self):
        shutil.rmtree(self.base)
        if self.env is None:
            os.environ.pop("CASHEL_BRIDGE_JOB", None)
        else:
            os.environ["CASHEL_BRIDGE_JOB"] = self.env

    def sound(self, asset, sound, name=None, content=None, bits=16):
        write_wav(os.path.join(self.job, "out", asset + ".wav"), sound, bits)
        self.add(asset, name, content)

    def add(self, asset, name=None, content=None):
        self.objects.append({
            "link": "game1/" + asset, "asset": asset, "name": name or asset.title(), "kind": "sound",
            "file": f"out/{asset}.wav", "back": f"back/{asset}.wav",
            **({"content": content} if content else {}),
        })

    def write_job(self, tool, arguments=None, way="job", job=None):
        job = job or {
            "layout": 1, "job": self.job_id, "plugin": "cashel.reaper-bridge", "tool": tool, "game": "game1",
            "app": {"name": "REAPER"}, "way": way, "arguments": arguments or {}, "objects": self.objects,
            "work": self.work,
        }
        with open(os.path.join(self.job, "job.json"), "w") as f:
            json.dump(job, f)

    def run_raw(self, script, setup=None, folder=SCRIPTS):
        lua = lua54.LuaRuntime(unpack_returned_tuples=True)
        lua.globals().SCRIPT_PATH = os.path.join(folder, script)
        lua.globals().LIST_FILES = lambda path: lua.table_from(
            sorted(n for n in os.listdir(path) if os.path.isfile(os.path.join(path, n)))
            if os.path.isdir(path) else [])
        lua.globals().LIST_DIRS = lambda path: lua.table_from(
            sorted(n for n in os.listdir(path) if os.path.isdir(os.path.join(path, n)))
            if os.path.isdir(path) else [])
        with open(STANDIN) as f:
            lua.execute(f.read())
        if setup:
            setup(lua.globals().STANDIN)
        lua.execute(f"dofile({json.dumps(os.path.join(folder, script))})")
        self.lua = lua
        return lua.globals().STANDIN

    def run_tool(self, tool, script, arguments=None, way="job", job=None, setup=None):
        self.write_job(tool, arguments, way, job)
        return self.run_raw(script, setup)

    def said(self):
        with open(os.path.join(self.job, "said.json")) as f:
            return json.load(f)

    def back(self, asset):
        return read_wav(os.path.join(self.job, "back", asset + ".wav"))

    def has_back(self, asset):
        return os.path.exists(os.path.join(self.job, "back", asset + ".wav"))

    def messages(self, s):
        return list(s.messages.values())

    # Trim.

    def test_trim_cuts_silence_with_pad(self):
        self.sound("hit", tone(0.5, lead=0.3, tail=0.4))
        s = self.run_tool("trim_sound", "trim.lua")
        self.assertTrue(s.quit)
        said = self.said()
        self.assertIn("kept", said["says"], said)
        _, rate, out = self.back("hit")
        self.assertAlmostEqual(len(out) / rate, 0.52, delta=0.005)
        self.assertTrue(abs(out[0]) < 0.01 and abs(out[-1]) < 0.01)

    def test_trim_between_times(self):
        self.sound("hit", tone(2.0))
        self.run_tool("trim_sound", "trim.lua", {"start": 0.5, "end": 1.25})
        _, rate, out = self.back("hit")
        self.assertEqual(len(out), int(0.75 * rate))

    def test_trim_keeps_the_level_of_mono_and_stereo_sounds(self):
        self.sound("mono", tone(0.5, amp=0.4, lead=0.2, tail=0.2))
        self.sound("both", tone(0.5, amp=0.6, channels=2, lead=0.2, tail=0.2), bits=24)
        s = self.run_tool("trim_sound", "trim.lua")
        channels, _, out = self.back("mono")
        self.assertEqual(channels, 1)
        self.assertAlmostEqual(db(peak(out)), db(0.4), delta=0.1)
        channels, _, out = self.back("both")
        self.assertEqual(channels, 2)
        self.assertAlmostEqual(db(peak(out)), db(0.6), delta=0.1)
        self.assertEqual(s.renders, 2)

    def test_trim_puts_right_a_mix_at_another_level(self):
        self.sound("hit", tone(0.5, amp=0.5, lead=0.2))
        s = self.run_tool("trim_sound", "trim.lua", setup=lambda s: setattr(s, "mix_gain", 0.8))
        _, _, out = self.back("hit")
        self.assertAlmostEqual(db(peak(out)), db(0.5), delta=0.1)
        self.assertEqual(s.renders, 2)

    def test_a_render_that_comes_out_silent_is_refused_at_once(self):
        silent = lambda s: setattr(s, "mix_gain", 0)
        cases = (
            ("trim_sound", "trim.lua", {}),
            ("normalise_sound", "normalise.lua", {"level": -3}),
            ("normalise_sound", "normalise.lua", {"to": "loudness", "level": -16}),
            ("make_loop", "loop.lua", {"crossfade": 0.1}),
            ("make_variations", "variations.lua", {"asset": "hit", "assets": ["hit_2"]}),
        )
        for tool, script, arguments in cases:
            with self.subTest(tool=tool, arguments=arguments):
                self.jobs += 1
                self.use_job(f"{self.jobs:024x}")
                self.sound("hit", tone(1.0, amp=0.5, lead=0.2))
                if tool == "make_variations":
                    self.sound("hit_2", tone(1.0))
                s = self.run_tool(tool, script, arguments, setup=silent)
                self.assertIn("came out of REAPER silent, so nothing was changed", self.said()["problem"])
                self.assertEqual(s.renders, 1)
                self.assertFalse(self.has_back("hit") or self.has_back("hit_2"))

    def test_the_stand_in_catches_an_unset_pan_law_and_a_mono_render(self):
        self.sound("hit", tone(0.5, amp=0.5, lead=0.2, tail=0.2))
        self.write_job("trim_sound")
        s = self.run_raw("trim.lua")
        # A project with no pan law of its own plays the middle at -3 dB,
        # and a one-channel render adds the two channels together.
        self.lua.execute(f"""
            reaper.Main_openProject("noprompt:" .. {json.dumps(os.path.join(self.job, "trim.rpp"))})
            local p = STANDIN.current
            p.panlaw = nil
            p.master.info.D_PANLAW = nil
            p.tracks[1].info.D_PANLAW = nil
            reaper.Main_OnCommand(42230, 0)
        """)
        _, _, out = read_wav(os.path.join(self.job, "render", "hit.wav"))
        self.assertLess(db(peak(out)), db(0.5) - 5)
        self.lua.execute("""
            local p = STANDIN.current
            p.panlaw = 1
            p.info.RENDER_CHANNELS = 1
            reaper.Main_OnCommand(42230, 0)
        """)
        _, _, out = read_wav(os.path.join(self.job, "render", "hit.wav"))
        self.assertAlmostEqual(db(peak(out)), db(1.0), delta=0.1)
        self.assertTrue(s.quit)

    def test_trim_refuses_silence_and_bad_times(self):
        self.sound("quiet", tone(1.0, amp=0.0))
        self.run_tool("trim_sound", "trim.lua")
        self.assertIn("quieter than -50 dB", self.said()["problem"])
        self.assertFalse(self.has_back("quiet"))
        self.run_tool("trim_sound", "trim.lua", {"start": 2, "end": 3})
        self.assertIn("inside the sound", self.said()["problem"])

    def test_trim_leaves_a_sound_with_nothing_to_cut(self):
        self.sound("full", tone(1.0))
        s = self.run_tool("trim_sound", "trim.lua")
        self.assertIn("no quiet start or end", self.said()["says"])
        self.assertFalse(self.has_back("full"))
        self.assertTrue(s.quit)
        self.run_tool("trim_sound", "trim.lua", {"start": 0, "end": 1.0})
        self.assertIn("cover the whole of Full", self.said()["says"])
        self.assertFalse(self.has_back("full"))

    def test_trim_several_and_times_for_one_only(self):
        self.sound("a", tone(0.4, lead=0.2))
        self.sound("b", tone(0.3, tail=0.5), bits=24)
        self.run_tool("trim_sound", "trim.lua")
        self.assertTrue(self.has_back("a") and self.has_back("b"))
        self.run_tool("trim_sound", "trim.lua", {"start": 0.1})
        self.assertIn("one sound at a time", self.said()["problem"])

    def test_a_mono_24_bit_render_with_an_odd_length_is_padded(self):
        frames, rate, _ = tone(0.2, amp=0.3, lead=0.1)
        frames = frames + [0.0] * 3  # 2403 frames: 7209 bytes of samples
        self.sound("tick", (frames, rate, 1), bits=24)
        self.run_tool("trim_sound", "trim.lua", {"start": 0.05})
        path = os.path.join(self.job, "back", "tick.wav")
        channels, _, out = read_wav(path)
        self.assertEqual(channels, 1)
        self.assertEqual(len(out) % 2, 1)
        self.assertEqual(os.path.getsize(path) % 2, 0)

    # Normalise.

    def test_normalise_peak(self):
        self.sound("hit", tone(0.5, amp=0.25))
        self.run_tool("normalise_sound", "normalise.lua", {"level": -3})
        _, _, out = self.back("hit")
        self.assertAlmostEqual(db(peak(out)), -3, delta=0.05)
        self.assertIn("now -3.0 dB", self.said()["says"])

    def test_normalise_loudness_held_at_true_peak(self):
        frames, rate, channels = tone(1.0, amp=0.05)
        frames[100] = 0.5
        self.sound("pad", (frames, rate, channels))
        self.run_tool("normalise_sound", "normalise.lua", {"to": "loudness", "level": -6})
        says = self.said()["says"]
        self.assertIn("held at -1 dB true peak", says)
        _, _, out = self.back("pad")
        self.assertLessEqual(db(peak(out)), -0.99)

    def test_normalise_loudness(self):
        self.sound("pad", tone(1.0, amp=0.1))
        self.run_tool("normalise_sound", "normalise.lua", {"to": "loudness", "level": -20})
        self.assertIn("to -20 LUFS", self.said()["says"])

    def test_normalise_puts_right_a_mix_at_another_level_every_way(self):
        # Peak, loudness, and loudness held at the true-peak ceiling.
        held = tone(1.0, amp=0.05)
        held[0][100] = 0.5
        cases = (
            ({"level": -3}, tone(1.0, amp=0.25), lambda out: db(peak(out)), -3),
            ({"to": "loudness", "level": -20}, tone(1.0, amp=0.1),
             lambda out: -0.691 + 10 * math.log10(sum(v * v for v in out) / len(out)), -20),
            ({"to": "loudness", "level": -6}, held, lambda out: db(peak(out)), -1),
        )
        for arguments, sound, measure, wanted in cases:
            with self.subTest(arguments=arguments):
                self.jobs += 1
                self.use_job(f"{self.jobs:024x}")
                self.sound("pad", sound)
                s = self.run_tool("normalise_sound", "normalise.lua", arguments,
                                  setup=lambda s: setattr(s, "mix_gain", 0.8))
                _, _, out = self.back("pad")
                self.assertAlmostEqual(measure(out), wanted, delta=0.1, msg=self.said())
                self.assertEqual(s.renders, 2)

    def test_normalise_refuses_loudness_for_a_sound_under_0_4_seconds(self):
        self.sound("step", tone(0.3, amp=0.3))
        self.run_tool("normalise_sound", "normalise.lua", {"to": "loudness"})
        self.assertIn("shorter than 0.4 seconds", self.said()["problem"])
        self.assertIn("to a peak instead", self.said()["problem"])
        self.run_tool("normalise_sound", "normalise.lua")
        self.assertIn("now -1.0 dB", self.said()["says"])

    def test_normalise_refuses_silence_and_bad_arguments(self):
        self.sound("quiet", tone(1.0, amp=0.0))
        self.run_tool("normalise_sound", "normalise.lua")
        self.assertIn("silent", self.said()["problem"])
        self.run_tool("normalise_sound", "normalise.lua", {"to": "loud"})
        self.assertIn('"peak" or "loudness"', self.said()["problem"])
        self.run_tool("normalise_sound", "normalise.lua", {"level": 3})
        self.assertIn("from -40 to 0", self.said()["problem"])

    # Loops.

    def test_loop_is_shorter_by_the_crossfade_and_seamless(self):
        # A rising ramp shows the seam: the loop's last sample must run on
        # into its first.
        rate = 8000
        frames = [n / (2 * rate) for n in range(2 * rate)]
        self.sound("wind", (frames, rate, 1))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.25})
        _, rate, out = self.back("wind")
        self.assertEqual(len(out), int(1.75 * rate))
        step = abs(out[0] - out[-1])
        self.assertLess(step, 0.01, (out[0], out[-1]))
        self.assertIn("loops every 1.750 s", self.said()["says"])

    def test_loop_keeps_the_level_through_the_crossfade(self):
        # Noise is unrelated to itself across the seam, so it is blended at
        # equal power: as loud in the middle of the blend as outside it, and
        # the part outside it is the sound as it was.
        self.sound("rain", noise(2.0))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.5})
        _, rate, out = self.back("rain")
        _, _, source = read_wav(os.path.join(self.job, "out", "rain.wav"))
        middle = out[int(0.15 * rate):int(0.35 * rate)]
        outside = out[int(0.6 * rate):int(1.4 * rate)]
        self.assertAlmostEqual(db(rms(middle)), db(rms(outside)), delta=1.0)
        self.assertAlmostEqual(db(peak(outside)), db(peak(source[int(0.6 * rate):int(1.4 * rate)])), delta=0.1)

    def test_loop_keeps_a_steady_hum_at_its_level(self):
        # A hum in step with itself across the seam: an equal-power fade
        # would make the middle 3 dB louder, so the parts are measured as
        # alike and blended at equal gain.
        self.sound("hum", tone(2.0, amp=0.9, freq=100))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.25})
        says = self.said()["says"]
        self.assertNotIn("Turned down", says)
        _, rate, out = self.back("hum")
        middle = out[int(0.1 * rate):int(0.15 * rate)]
        outside = out[int(0.6 * rate):int(1.4 * rate)]
        self.assertAlmostEqual(db(rms(middle)), db(rms(outside)), delta=0.1)
        self.assertLessEqual(peak(out), 0.9001)
        self.assertNotIn("out of step", says)

    def test_loop_keeps_a_hum_with_noise_over_it_at_its_level(self):
        # Partly alike: the hum is in step across the seam and the noise
        # over it is not. Equal power would make the middle of the blend
        # about 2.4 dB louder.
        hum, rate, _ = tone(2.0, amp=0.4, freq=100)
        hiss, _, _ = noise(2.0, amp=0.3)
        self.sound("engine", ([a + b for a, b in zip(hum, hiss)], rate, 1))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.5})
        says = self.said()["says"]
        self.assertNotIn("out of step", says)
        _, rate, out = self.back("engine")
        middle = out[int(0.15 * rate):int(0.35 * rate)]
        outside = out[int(0.6 * rate):int(1.4 * rate)]
        self.assertAlmostEqual(db(rms(middle)), db(rms(outside)), delta=0.4)

    def test_loop_says_when_a_hum_is_out_of_step_and_keeps_its_end(self):
        # A 100 Hz hum ending half a cycle out of step with its start: the
        # middle of any crossfade dips. The loop keeps the end it was
        # given, and the tool says how to fix it.
        self.sound("hum", tone(2.1, amp=0.5, freq=100))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.25, "end": 2.005})
        says = self.said()["says"]
        self.assertIn("loops every 1.755 s", says)
        self.assertIn("out of step, so the middle of the crossfade dips", says)
        self.assertIn("undo this change in Studio, then loop it again with end or start moved by part of one "
                      "cycle", says)
        self.assertNotIn("takes back all", says)
        # A quarter of a cycle out of step is unrelated, blended at equal
        # power and not reported.
        self.use_job("1" * 24)
        self.sound("hum", tone(2.1, amp=0.5, freq=100))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.25, "end": 2.0025})
        says = self.said()["says"]
        self.assertNotIn("out of step", says)
        _, rate, out = self.back("hum")
        middle = out[int(0.1 * rate):int(0.15 * rate)]
        outside = out[int(0.6 * rate):int(1.4 * rate)]
        self.assertAlmostEqual(db(rms(middle)), db(rms(outside)), delta=0.2)

    def test_loop_says_undo_takes_back_every_sound_in_the_call(self):
        # One call that looped two sounds is one change in Studio, so the
        # advice says Undo takes both back.
        self.sound("hum", tone(2.005, amp=0.5, freq=100))
        self.sound("rain", noise(2.0))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.25})
        says = self.said()["says"]
        self.assertEqual(says.count("out of step"), 1)
        self.assertIn("takes back all 2 sounds this call looped", says)
        self.assertIn("loop this one again on its own with end or start moved", says)
        self.assertIn("loop the others again as before", says)

    def test_loop_takes_noise_with_a_steady_offset_as_unrelated(self):
        # A steady offset is the same at both ends, but the noise over it
        # is not: it is blended at equal power, so the noise keeps its
        # level through the crossfade.
        hiss, rate, _ = noise(2.0, amp=0.05)
        self.sound("rain", ([0.2 + v for v in hiss], rate, 1))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.5})
        _, rate, out = self.back("rain")

        def level(part):
            mean = sum(part) / len(part)
            return db(rms([v - mean for v in part]))

        middle = out[int(0.15 * rate):int(0.35 * rate)]
        outside = out[int(0.6 * rate):int(1.4 * rate)]
        self.assertAlmostEqual(level(middle), level(outside), delta=0.75)

    def test_loop_turns_down_a_blend_that_would_clip(self):
        # Loud noise: equal power keeps its level, but its peaks can add up.
        self.sound("rain", noise(2.0, amp=0.95))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.5})
        says = self.said()["says"]
        self.assertIn("so the crossfade doesn't clip", says)
        _, _, out = self.back("rain")
        self.assertLessEqual(peak(out), 0.981)

    def test_loop_refuses_a_long_crossfade(self):
        self.sound("wind", tone(1.0))
        self.run_tool("make_loop", "loop.lua", {"crossfade": 0.5})
        self.assertIn("at most a third", self.said()["problem"])

    # Variations.

    def test_variations_fill_the_copies_only(self):
        self.sound("step", tone(0.5, amp=0.5))
        for name in ("step_2", "step_3", "step_4"):
            self.sound(name, tone(0.5, amp=0.5))
        self.run_tool("make_variations", "variations.lua",
                      {"asset": "step", "assets": ["step_2", "step_3", "step_4"], "speed": 10})
        self.assertFalse(self.has_back("step"))
        lengths = set()
        for name in ("step_2", "step_3", "step_4"):
            _, rate, out = self.back(name)
            lengths.add(round(len(out) / rate, 3))
            self.assertLessEqual(peak(out), 0.99)
        self.assertEqual(len(lengths), 3)
        self.assertIn("Made 3 variations", self.said()["says"])
        self.assertIn("pitch +1.0 semitones", self.said()["says"])

    def test_variations_made_only_louder_or_quieter_keep_that_level(self):
        self.sound("hit", tone(0.5, amp=0.25))
        self.sound("hit_2", tone(0.5))
        self.sound("hit_3", tone(0.5))
        self.run_tool("make_variations", "variations.lua",
                      {"asset": "hit", "assets": ["hit_2", "hit_3"], "pitch": 0, "volume": 4})
        says = self.said()["says"]
        self.assertIn("Hit_2: pitch +0.0 semitones, speed +0%, volume +4.0 dB.", says)
        self.assertIn("Hit_3: pitch +0.0 semitones, speed +0%, volume -4.0 dB.", says)
        for name, change in (("hit_2", 4), ("hit_3", -4)):
            _, _, out = self.back(name)
            self.assertAlmostEqual(db(peak(out)), db(0.25) + change, delta=0.1, msg=says)

    def test_variations_stay_under_full_scale_when_pitch_adds_to_the_peak(self):
        self.sound("hit", tone(0.5, amp=0.7))
        for name in ("hit_2", "hit_3", "hit_4"):
            self.sound(name, tone(0.5))
        s = self.run_tool("make_variations", "variations.lua",
                          {"asset": "hit", "assets": ["hit_2", "hit_3", "hit_4"], "volume": 6},
                          setup=lambda s: setattr(s, "pitch_overshoot", 1.6))
        self.assertIn("says", self.said(), self.said())
        for name in ("hit_2", "hit_3", "hit_4"):
            _, _, out = self.back(name)
            self.assertLessEqual(peak(out), 0.9801)
        self.assertGreater(s.renders, 3)

    def test_variations_refuse_the_source_as_a_copy(self):
        self.sound("step", tone(0.5))
        self.run_tool("make_variations", "variations.lua", {"asset": "step", "assets": ["step"]})
        self.assertIn("never the one you start from", self.said()["problem"])

    # Every background job.

    def test_job_checks(self):
        self.sound("hit", tone(0.5))
        s = self.run_tool("trim_sound", "trim.lua", job={
            "layout": 1, "job": self.job_id, "plugin": "someone.else", "tool": "trim_sound", "game": "game1",
            "app": {"name": "REAPER"}, "way": "job", "arguments": {}, "objects": self.objects, "work": self.work})
        self.assertIn("incomplete", self.said()["problem"])
        self.assertTrue(s.quit)
        self.objects[0]["file"] = "out/../hit.wav"
        self.run_tool("trim_sound", "trim.lua")
        self.assertIn("incomplete", self.said()["problem"])
        self.objects[0]["file"] = "out/hit.wav"
        self.run_tool("normalise_sound", "trim.lua")
        self.assertIn("incomplete", self.said()["problem"])

    def test_old_reaper_is_refused(self):
        self.sound("hit", tone(0.5, lead=0.2))
        self.write_job("trim_sound")
        self.run_raw("trim.lua", lambda s: setattr(s, "version", "6.83/linux"))
        self.assertIn("REAPER 7 or newer", self.said()["problem"])

    def test_the_script_finds_its_folder_without_an_action_context(self):
        self.sound("hit", tone(0.5, lead=0.2))
        self.write_job("trim_sound")
        s = self.run_raw("trim.lua", lambda s: setattr(s, "script", ""))
        self.assertIn("kept", self.said()["says"])
        self.assertTrue(s.quit)

    def test_a_tool_run_by_hand_outside_studio_says_so_and_stays_open(self):
        del os.environ["CASHEL_BRIDGE_JOB"]
        s = self.run_raw("loop.lua")
        self.assertFalse(s.quit)
        self.assertIn("Start this tool from Studio", self.messages(s)[0])
        self.assertFalse(os.path.exists(os.path.join(self.job, "said.json")))

    def test_a_job_reaper_cannot_read_is_named_and_reaper_stays_open(self):
        os.environ["CASHEL_BRIDGE_JOB"] = os.path.join(self.base, "elsewhere")
        s = self.run_raw("loop.lua")
        self.assertFalse(s.quit)
        self.assertIn("could not read the job", self.messages(s)[0])

    def test_a_tool_run_by_hand_in_the_reaper_opened_for_edit_leaves_it_open(self):
        s = self.open_edit()
        self.assertFalse(s.quit)
        with open(os.path.join(self.job, "job.json")) as f:
            job = f.read()
        said = os.path.join(self.job, "said.json")
        before = open(said).read() if os.path.exists(said) else None
        s = self.run_raw("trim.lua")
        self.assertFalse(s.quit)
        self.assertIn("Start this tool from Studio", self.messages(s)[0])
        self.assertEqual(open(said).read() if os.path.exists(said) else None, before)
        with open(os.path.join(self.job, "job.json")) as f:
            self.assertEqual(f.read(), job)

    def test_a_tool_that_cannot_load_its_helpers_says_so_and_stays_open(self):
        lonely = os.path.join(self.base, "lonely")
        os.makedirs(lonely)
        shutil.copy(os.path.join(SCRIPTS, "trim.lua"), lonely)
        self.sound("hit", tone(0.5, lead=0.2))
        self.write_job("trim_sound")
        s = self.run_raw("trim.lua", folder=lonely)
        self.assertFalse(s.quit)
        self.assertIn("could not load its own files", self.messages(s)[0])

    def test_a_broken_wav_is_refused(self):
        self.sound("hit", tone(0.5))
        path = os.path.join(self.job, "out", "hit.wav")
        with open(path, "ab") as f:
            f.write(b"xx")
        self.run_tool("trim_sound", "trim.lua")
        self.assertIn("not a WAV file", self.said()["problem"])

    def test_a_wav_without_its_last_pad_byte_is_refused_as_studio_refuses_it(self):
        frames, rate, _ = tone(0.2, amp=0.3)
        frames = frames + [0.0] * 3  # 1603 frames: 4809 bytes of samples
        write_wav(os.path.join(self.job, "out", "tick.wav"), (frames, rate, 1), bits=24, pad=False)
        self.add("tick")
        self.run_tool("trim_sound", "trim.lua")
        self.assertIn("not a WAV file it can read", self.said()["problem"])

    def test_a_sound_over_128_mb_is_refused_as_too_big(self):
        self.sound("huge", tone(0.1))
        with open(os.path.join(self.job, "out", "huge.wav"), "r+b") as f:
            f.truncate(129 * 1024 * 1024)
        self.run_tool("trim_sound", "trim.lua")
        self.assertIn("bigger than 128 MB", self.said()["problem"])

    def test_too_much_sound_for_one_call_is_refused_plainly(self):
        rate, minutes = 8000, 11
        for name in ("long_a", "long_b"):
            data = b"\0" * (rate * 60 * minutes * 2)
            with open(os.path.join(self.job, "out", name + ".wav"), "wb") as f:
                f.write(b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " + struct.pack(
                    "<IHHIIHH", 16, 1, 1, rate, rate * 2, 2, 16) + b"data" + struct.pack("<I", len(data)) + data)
            self.add(name)
        s = self.run_tool("normalise_sound", "normalise.lua")
        self.assertIn("22.0 minutes long in all", self.said()["problem"])
        self.assertIn("Send fewer sounds", self.said()["problem"])
        self.assertEqual(s.renders, 0)

    def test_a_call_that_runs_out_of_time_changes_nothing(self):
        for name in ("a", "b", "c"):
            self.sound(name, tone(0.3, lead=0.1))
        s = self.run_tool("trim_sound", "trim.lua", setup=lambda s: setattr(s, "render_seconds", 130))
        self.assertIn("ran out of time after 2 of 3 sounds, so nothing was changed", self.said()["problem"])
        self.assertFalse(any(self.has_back(name) for name in ("a", "b", "c")))
        self.assertTrue(s.quit)

    def test_jobs_close_the_tabs_they_opened_before_quitting(self):
        self.sound("a", tone(0.3, lead=0.1))
        self.sound("b", tone(0.3, lead=0.1))
        for new_tabs in (False, True):
            s = self.run_tool("trim_sound", "trim.lua", setup=lambda s: setattr(s, "new_tabs", new_tabs))
            self.assertTrue(s.quit)
            self.assertEqual(list(s.open_at_quit.values()), [""])
            # One working project for the whole call, so one entry in
            # REAPER's recent list rather than one for each sound.
            self.assertEqual(list(s.closed.values()), [os.path.join(self.job, "trim.rpp")])
            self.assertEqual(list(s.recent.values()), [os.path.join(self.job, "trim.rpp")])
            self.assertEqual(self.messages(s), [])

    # The linked project.

    def open_edit(self, content="c1", sound=None, setup=None):
        self.sound("theme", sound or tone(1.0, amp=0.3, channels=2), name="Theme", content=content)
        self.window = self.run_tool("edit_in_reaper", "edit.lua", way="open", setup=setup)
        return self.window

    def again(self, content="c1", sound=None, setup=None, close=True):
        """Studio opens the sound again, in a new job, once REAPER has closed."""
        if close and self.window:
            self.window.exit()
        self.jobs += 1
        self.use_job(f"{self.jobs:024x}")
        return self.open_edit(content, sound, setup)

    def locking(self, *paths):
        """A setup that leaves these files there but unopenable, as a virus
        checker or a sync app holding them does."""
        def setup(standin):
            for path in paths:
                standin.locked[path] = True
        return setup

    def take(self, content):
        """Studio takes what came back, and notes which copy of the sound that is."""
        os.remove(os.path.join(self.job, "back", "theme.wav"))
        with open(os.path.join(self.work, "theme.studio.json"), "w") as f:
            json.dump({"content": content}, f)

    def note(self):
        with open(os.path.join(self.work, "theme.open.json")) as f:
            return json.load(f)

    def media(self, job_id):
        return os.path.join(self.work, "theme-media", job_id + ".wav")

    def delete_previous(self, *numbers):
        """As the person may, in the work folder: projects from before are theirs to delete."""
        for n in numbers:
            os.unlink(os.path.join(self.work, f"theme-previous-{n:024x}.rpp"))

    def change_and_save(self, s, volume):
        item = s.current.tracks[1]["items"][1]
        item["takes"][1]["info"]["D_VOL"] = volume
        s.touch(s.current)
        s.save(s.current)

    def test_edit_links_a_project_and_sends_each_save(self):
        s = self.open_edit()
        self.assertEqual(self.messages(s), [])
        kept = os.path.join(self.work, "theme.rpp")
        self.assertTrue(os.path.exists(kept))
        with open(os.path.join(self.work, "theme.studio.json")) as f:
            self.assertEqual(json.load(f), {"content": "c1"})
        self.assertTrue(os.path.exists(os.path.join(self.work, "theme-media", self.job_id + ".wav")))
        self.assertEqual(s.current.dirty, 0)
        s.tick(0.5)
        s.tick(0.5)
        self.assertFalse(self.has_back("theme"))
        # The person turns the sound down and saves.
        self.change_and_save(s, 0.5)
        s.tick(0.5)
        channels, _, out = self.back("theme")
        self.assertEqual(channels, 2)
        self.assertAlmostEqual(db(peak(out)), db(0.15), delta=0.1)
        # A save with nothing new renders nothing.
        os.remove(os.path.join(self.job, "back", "theme.wav"))
        before = s.renders
        s.touch(s.current)
        s.save(s.current)
        s.tick(0.5)
        self.assertEqual(s.renders, before)

    def test_edit_sends_a_mono_sound_back_in_mono_at_its_level(self):
        s = self.open_edit(sound=tone(1.0, amp=0.4))
        self.change_and_save(s, 0.5)
        s.tick(0.5)
        channels, _, out = self.back("theme")
        self.assertEqual(channels, 1)
        self.assertAlmostEqual(db(peak(out)), db(0.2), delta=0.1)

    def test_edit_passes_on_the_persons_own_render(self):
        s = self.open_edit()
        target = os.path.join(self.job, "render", "theme.wav")
        self.lua.execute("reaper.Main_OnCommand(42230, 0)")
        self.assertTrue(os.path.exists(target))
        s.tick(0.5)
        s.tick(0.5)
        self.assertFalse(self.has_back("theme"))
        s.tick(0.5)
        self.assertTrue(self.has_back("theme"))
        self.assertFalse(os.path.exists(target))

    def test_edit_reopens_in_step_and_keeps_a_stale_project(self):
        self.open_edit("c1")
        # Studio kept the save, so the next session reopens the same
        # project, and with nothing unsent, renders nothing.
        s = self.again("c1")
        self.assertEqual(self.messages(s), [])
        self.assertEqual(s.renders, 0)
        with open(os.path.join(self.work, "theme.rpp")) as f:
            first = f.read()
        # The sound changed in Studio: a new project, the old one kept.
        s = self.again("c2")
        self.assertIn("previous REAPER project", self.messages(s)[0])
        previous = os.path.join(self.work, f"theme-previous-{self.job_id}.rpp")
        with open(previous) as f:
            self.assertEqual(f.read(), first)

    def test_edit_sends_a_save_made_as_the_project_closed_next_time(self):
        s = self.open_edit("c1")
        # The person closes the tab and saves at REAPER's question: the
        # project is written and gone before the next look.
        self.change_and_save(s, 0.5)
        s.close(s.current)
        s.tick(0.5)
        self.assertFalse(self.has_back("theme"))
        self.assertIn("was not sent to Studio", self.messages(s)[0])
        self.assertIn("Open the sound again with Edit in REAPER", self.messages(s)[0])
        self.assertEqual(len(s.defers), 0)
        # The next Edit in REAPER sends it.
        s = self.again("c1")
        self.assertIn("had not reached Studio, so it was sent now", self.messages(s)[0])
        channels, _, out = self.back("theme")
        self.assertAlmostEqual(db(peak(out)), db(0.15), delta=0.1)
        # And once sent, the one after sends nothing.
        s = self.again("c1")
        self.assertEqual(s.renders, 0)
        self.assertFalse(self.has_back("theme"))

    def test_edit_tries_again_when_a_render_failed(self):
        s = self.open_edit("c1")
        target = os.path.join(self.job, "render", "theme.wav")
        s.locked[target] = True
        self.change_and_save(s, 0.5)
        s.tick(0.5)
        self.assertIn("could not render it for Studio. Save again to retry", self.messages(s)[0])
        self.assertFalse(self.has_back("theme"))
        # Saved again with the file as it was: it is still not what Studio
        # last got, so it goes now.
        s.locked[target] = None
        self.lua.execute("STANDIN.touch(STANDIN.current) STANDIN.current.dirty = 0")
        s.tick(0.5)
        _, _, out = self.back("theme")
        self.assertAlmostEqual(db(peak(out)), db(0.15), delta=0.1)
        self.assertEqual(len(self.messages(s)), 1)

    def test_edit_closed_with_nothing_unsent_is_quiet(self):
        s = self.open_edit("c1")
        self.change_and_save(s, 0.5)
        s.tick(0.5)
        self.assertTrue(self.has_back("theme"))
        self.take("c2")
        s.close(s.current)
        s.tick(0.5)
        self.assertEqual(self.messages(s), [])
        s = self.again("c2")
        self.assertEqual(self.messages(s), [])
        self.assertEqual(s.renders, 0)

    def test_edit_sends_a_save_studio_never_took_next_time(self):
        s = self.open_edit("c1")
        self.change_and_save(s, 0.5)
        # Studio had closed, so nothing took this one.
        s.tick(0.5)
        self.assertTrue(self.has_back("theme"))
        s = self.again("c1")
        self.assertIn("had not reached Studio, so it was sent now", self.messages(s)[0])
        _, _, out = self.back("theme")
        self.assertAlmostEqual(db(peak(out)), db(0.15), delta=0.1)
        # A save that leaves the sound as it was is sent once more, not every time.
        s = self.again("c1")
        self.assertEqual(self.messages(s), [])
        self.assertEqual(s.renders, 0)

    def test_edit_refuses_a_second_window_while_one_is_open(self):
        s = self.open_edit("c1")
        first = self.job_id
        self.assertEqual(self.note()["job"], first)
        self.assertAlmostEqual(self.note()["at"], time.time(), delta=5)
        self.change_and_save(s, 0.5)
        with open(os.path.join(self.work, "theme.rpp")) as f:
            saved = f.read()
        for content in ("c1", "c2"):
            second = self.again(content, close=False)
            self.assertIn("still open in another REAPER window", self.messages(second)[0])
            self.assertEqual(len(second.defers), 0)
            self.assertEqual(second.renders, 0)
            second.exit()
        with open(os.path.join(self.work, "theme.rpp")) as f:
            self.assertEqual(f.read(), saved)
        self.assertEqual([n for n in os.listdir(self.work) if "-previous-" in n], [])
        self.assertEqual(self.note()["job"], first)

    def test_edit_says_it_is_open_until_it_closes(self):
        s = self.open_edit("c1")
        path = os.path.join(self.work, "theme.open.json")
        old = {"job": self.job_id, "at": 5}
        with open(path, "w") as f:
            json.dump(old, f)
        s.tick(1)
        s.tick(5)
        self.assertAlmostEqual(self.note()["at"], time.time(), delta=5)
        s.close(s.current)
        s.tick(0.5)
        self.assertFalse(os.path.exists(path))
        # REAPER quitting with the project open takes the note away too.
        s = self.again("c1")
        self.assertTrue(os.path.exists(path))
        s.exit()
        self.assertFalse(os.path.exists(path))

    def test_edit_opens_again_after_reaper_stopped_by_itself(self):
        self.open_edit("c1")
        path = os.path.join(self.work, "theme.open.json")
        for note in ({"job": "f" * 24, "at": time.time() - 200}, {"job": "f" * 24}, [], {"at": "now"}):
            with open(path, "w") as f:
                json.dump(note, f)
            s = self.again("c1")
            self.assertEqual(self.messages(s), [])
            self.assertEqual(self.note()["job"], self.job_id)
        with open(path, "w") as f:
            f.write("{")
        self.assertEqual(self.messages(self.again("c1")), [])

    def test_edit_that_could_not_open_leaves_no_note(self):
        self.open_edit("c1")
        s = self.again("c1", setup=self.locking(os.path.join(self.work, "theme.rpp")))
        self.assertIn("could not read the REAPER project", self.messages(s)[0])
        self.assertFalse(os.path.exists(os.path.join(self.work, "theme.open.json")))

    def test_edit_save_as_unlinks(self):
        s = self.open_edit()
        self.assertEqual(s.current.sinfo["RENDER_FILE"], self.job + "/render")
        s.current.path = os.path.join(self.base, "mine.rpp")
        s.tick(0.5)
        self.assertIn("no longer the one linked", self.messages(s)[0])
        self.assertIn("Save it once more", self.messages(s)[0])
        self.assertEqual(len(s.defers), 0)
        # It no longer renders into the folder that Studio clears away.
        self.assertEqual(s.current.sinfo["RENDER_FILE"], "")

    def test_edit_save_as_keeps_a_folder_the_person_chose_to_render_to(self):
        s = self.open_edit()
        mine = os.path.join(self.base, "bounces")
        s.current.sinfo["RENDER_FILE"] = mine
        s.current.path = os.path.join(self.base, "mine.rpp")
        s.tick(0.5)
        self.assertEqual(s.current.sinfo["RENDER_FILE"], mine)

    def test_edit_never_removes_a_project(self):
        for n in range(1, 7):
            self.again(f"c{n}")
        names = os.listdir(self.work)
        previous = [n for n in names if "-previous-" in n and n.endswith(".rpp")]
        self.assertEqual(len(previous), 5)
        media = os.listdir(os.path.join(self.work, "theme-media"))
        self.assertEqual(len(media), 6)
        with open(os.path.join(self.work, "theme.bridge.json")) as f:
            record = json.load(f)
        self.assertNotIn("previous", record)
        self.assertIn(record["media"] + ".wav", media)

    def test_edit_keeps_a_copy_of_the_sound_an_older_project_still_names(self):
        self.open_edit("c1")
        first = os.path.join(self.work, "theme-media", JOB_ID + ".wav")
        self.assertTrue(os.path.exists(first))
        s = self.again("c2")
        # The person copies the first project's item into the new one.
        self.lua.execute(f"""
            local S = STANDIN
            local t = S.current.tracks[1]
            local it = {{ info = {{ D_POSITION = 1, D_LENGTH = 1 }}, takes = {{}}, track = t }}
            it.takes[1] = {{ info = {{ D_VOL = 1 }}, item = it, source = S.read_wav({json.dumps(first)}) }}
            t.items[#t.items + 1] = it
            S.touch(S.current)
            S.save(S.current)
        """)
        with open(os.path.join(self.work, "theme.rpp")) as f:
            self.assertIn(JOB_ID + ".wav", f.read())
        previous = lambda n: os.path.join(self.work, f"theme-previous-{n:024x}.rpp")
        # The person deletes the first project. The one after still uses its sound.
        self.delete_previous(1)
        self.again("c3")
        self.assertTrue(os.path.exists(previous(2)))
        self.assertTrue(os.path.exists(first))
        # Once no project names it, it goes too.
        self.delete_previous(2)
        self.again("c4")
        self.assertFalse(os.path.exists(first))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 2)

    def test_edit_keeps_every_copy_while_a_kept_project_cant_be_read(self):
        # The person deletes the last project to name the first copy, but
        # another project is held by some program: it is there, so nothing
        # is taken for unused.
        for n in range(1, 5):
            self.again(f"c{n}")
        self.delete_previous(2)
        held = os.path.join(self.work, f"theme-previous-{3:024x}.rpp")
        self.again("c5", setup=self.locking(held))
        self.assertTrue(os.path.exists(self.media(f"{1:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 5)
        # Once it can be read again, the next change removes what no
        # project names.
        self.again("c6")
        self.assertFalse(os.path.exists(self.media(f"{1:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 5)

    def test_edit_keeps_the_copies_the_persons_own_projects_name(self):
        # The person saved copies with Save As, which REAPER starts in the
        # work folder: one into a folder of its own, one beside the
        # linked project. Neither is a project the bridge keeps track of.
        self.open_edit("c1")
        os.makedirs(os.path.join(self.work, "old"))
        shutil.copy(os.path.join(self.work, "theme.rpp"), os.path.join(self.work, "old", "first.rpp"))
        self.again("c2")
        shutil.copy(os.path.join(self.work, "theme.rpp"), os.path.join(self.work, "mine.rpp"))
        for n in range(3, 7):
            self.again(f"c{n}")
        self.delete_previous(1, 2, 3)
        self.again("c7")
        self.assertTrue(os.path.exists(self.media(JOB_ID)))
        self.assertTrue(os.path.exists(self.media(f"{1:024x}")))
        # A copy only the deleted projects named goes.
        self.assertFalse(os.path.exists(self.media(f"{2:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 6)

    def test_edit_removes_nothing_past_what_it_reads(self):
        for n in range(1, 5):
            self.again(f"c{n}")
        self.delete_previous(2, 3)
        # A project in the work folder too big to read: nothing goes.
        huge = os.path.join(self.work, "huge.rpp")
        with open(huge, "wb") as f:
            f.truncate(32 * 1024 * 1024 + 1)
        self.again("c5")
        self.assertTrue(os.path.exists(self.media(f"{1:024x}")))
        os.remove(huge)
        # More projects than it reads: nothing goes either.
        for n in range(1024):
            with open(os.path.join(self.work, f"note-{n}.rpp"), "w") as f:
                f.write("<REAPER_PROJECT\n>\n")
        self.again("c6")
        self.assertTrue(os.path.exists(self.media(f"{1:024x}")))
        self.assertTrue(os.path.exists(self.media(f"{2:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 6)
        # Over 256 MB of projects in all, each under 32 MB: nothing goes.
        for n in range(1024):
            os.remove(os.path.join(self.work, f"note-{n}.rpp"))
        for n in range(9):
            with open(os.path.join(self.work, f"big-{n}.rpp"), "wb") as f:
                f.truncate(30 * 1024 * 1024)
        self.again("c7")
        self.assertTrue(os.path.exists(self.media(f"{1:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 7)

    def test_edit_refuses_a_linked_project_it_cant_read(self):
        self.open_edit("c1")
        kept = os.path.join(self.work, "theme.rpp")
        with open(kept, "rb") as f:
            text = f.read()
        s = self.again("c1", setup=self.locking(kept))
        self.assertIn("could not read the REAPER project for Theme", self.messages(s)[0])
        self.assertIn("virus checker", self.messages(s)[0])
        self.assertEqual(len(s.defers), 0)
        self.assertNotIn(kept, list(s.recent.values()))
        with open(kept, "rb") as f:
            self.assertEqual(f.read(), text)
        # With no save on record, as when the bridge's own note is gone, it
        # still refuses before REAPER opens the project.
        os.remove(os.path.join(self.work, "theme.bridge.json"))
        s = self.again("c1", setup=self.locking(kept))
        self.assertIn("could not read the REAPER project for Theme", self.messages(s)[0])
        self.assertEqual(len(s.defers), 0)
        self.assertNotIn(kept, list(s.recent.values()))

    def test_edit_opens_a_big_project_and_sends_its_changes(self):
        # The linked project is read a block at a time, so one of any size
        # opens and its saves go.
        s = self.open_edit("c1")
        s.close(s.current)
        s.tick(0.5)
        kept = os.path.join(self.work, "theme.rpp")
        with open(kept, "ab") as f:
            f.truncate(32 * 1024 * 1024 + 1)
        s = self.again("c1")
        self.assertEqual(len(self.messages(s)), 1)
        self.assertIn("had not reached Studio, so it was sent now", self.messages(s)[0])
        self.assertTrue(self.has_back("theme"))
        self.assertEqual(len(s.defers), 1)
        # A big save is seen and sent.
        os.remove(os.path.join(self.job, "back", "theme.wav"))
        before = s.renders
        self.lua.execute("STANDIN.touch(STANDIN.current) STANDIN.current.dirty = 0")
        with open(kept, "ab") as f:
            f.truncate(40 * 1024 * 1024)
        s.tick(0.5)
        self.assertEqual(s.renders, before + 1)
        self.assertTrue(self.has_back("theme"))
        self.assertEqual(len(self.messages(s)), 1)
        # A save with nothing new is not.
        self.lua.execute("STANDIN.touch(STANDIN.current) STANDIN.current.dirty = 0")
        s.tick(0.5)
        self.assertEqual(s.renders, before + 1)
        self.assertEqual(len(s.defers), 1)

    def test_edit_says_a_save_it_cant_read_was_not_sent(self):
        s = self.open_edit("c1")
        kept = os.path.join(self.work, "theme.rpp")
        self.lua.execute("STANDIN.touch(STANDIN.current) STANDIN.current.dirty = 0")
        s.locked[kept] = True
        s.tick(0.5)
        self.assertIn("could not read it, so it was not sent", self.messages(s)[0])
        self.assertFalse(self.has_back("theme"))
        self.assertEqual(len(s.defers), 1)
        # Once it can be read, the next save goes.
        s.locked[kept] = None
        self.change_and_save(s, 0.5)
        s.tick(0.5)
        self.assertTrue(self.has_back("theme"))

    def test_edit_passes_over_reapers_backups_when_it_removes_copies(self):
        # REAPER's timestamped backups, one for each save, pile up in a
        # folder of their own. They are not projects, so they never stop
        # the bridge removing copies no project uses.
        for n in range(1, 5):
            self.again(f"c{n}")
        self.delete_previous(2)
        backups = os.path.join(self.work, "Backups")
        os.makedirs(backups)
        for n in range(4097):
            with open(os.path.join(backups, f"theme-2026-12-16_{n:06d}.rpp-bak"), "w") as f:
                f.write("<REAPER_PROJECT\n>\n")
        self.again("c5")
        self.assertFalse(os.path.exists(self.media(f"{1:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 4)
        self.delete_previous(3)
        # Past 65,536 files in one folder, it can't see every project, so
        # every copy is kept.
        for n in range(4097, 65537):
            open(os.path.join(backups, f"theme-2026-12-16_{n:06d}.rpp-bak"), "w").close()
        self.again("c6")
        self.assertTrue(os.path.exists(self.media(f"{2:024x}")))
        self.assertEqual(len(os.listdir(os.path.join(self.work, "theme-media"))), 5)

    def test_edit_keeps_the_persons_other_render_settings(self):
        s = self.open_edit()
        self.lua.execute("""
            local p = STANDIN.current
            p.info.RENDER_SETTINGS = 2 | 512 | 2048
            reaper.Main_SaveProject(p, false)
        """)
        self.again("c1")
        s = self.again("c1")
        self.assertEqual(int(s.current.info.RENDER_SETTINGS), 512 | 2048)

    def test_edit_refuses_two_sounds(self):
        self.sound("a", tone(0.5))
        s = self.open_edit()
        self.assertIn("exactly one sound", self.messages(s)[0])

    # Stems from the linked project.

    def write_song(self):
        media = os.path.join(self.work, "theme-media")
        write_wav(os.path.join(media, "drums.wav"), tone(1.0, amp=0.2, freq=100))
        write_wav(os.path.join(media, "bass.wav"), tone(0.5, amp=0.4, freq=55))
        kept = os.path.join(self.work, "theme.rpp")
        with open(kept, "w") as f:
            f.write('<REAPER_PROJECT 0.1 "7.0" 0\n  PANLAW 1\n'
                    '  <TRACK "Drums"\n    <ITEM\n      N D_LENGTH 1\n      N D_POSITION 0\n'
                    '      FILE "theme-media/drums.wav"\n    >\n  >\n'
                    '  <TRACK "Bass"\n    <ITEM\n      N D_LENGTH 0.5\n      N D_POSITION 0.5\n'
                    '      FILE "theme-media/bass.wav"\n    >\n  >\n>\n')
        with open(kept) as f:
            return kept, f.read()

    def test_stems_render_each_named_track(self):
        self.open_edit("c1", sound=tone(1.0, amp=0.3))
        kept, before = self.write_song()
        self.objects = []
        self.sound("theme", tone(1.0, amp=0.3), name="Theme", content="c1")
        self.sound("theme_drums", tone(1.0), name="Theme drums")
        self.sound("theme_bass", tone(1.0), name="Theme bass")
        # The person keeps timestamped backups and undo history.
        backups = os.path.join(self.work, "Backups")
        os.makedirs(backups)
        theirs = os.path.join(backups, "theme-2026-12-01_120000.rpp-bak")
        with open(theirs, "w") as f:
            f.write("theirs")
        # A job Studio had to stop left its copy. One still running, and a
        # project of the person's own with a name like it, stay.
        running = "a" * 24
        os.makedirs(os.path.join(self.root, "jobs", running))
        stay = [f"theme-stems-{running}.rpp", "theme-stems-mine.rpp"]
        for name in stay + [f"theme-stems-{'b' * 24}.rpp", f"theme-stems-{'b' * 24}.rpp-bak"]:
            shutil.copy(kept, os.path.join(self.work, name))
        s = self.run_tool("render_stems", "stems.lua",
                          {"asset": "theme", "assets": ["theme_drums", "theme_bass"], "tracks": ["drums", " Bass"]},
                          setup=lambda s: setattr(s, "backups", True))
        said = self.said()
        self.assertIn("Rendered 2 stems of Theme, each 1.000 s long", said.get("says", ""), said)
        self.assertGreater(s.saves, 0)
        self.assertEqual(os.listdir(backups), [os.path.basename(theirs)])
        channels, rate, drums = self.back("theme_drums")
        _, _, bass = self.back("theme_bass")
        self.assertEqual(channels, 1)
        self.assertEqual(len(drums), len(bass))
        self.assertAlmostEqual(db(peak(drums)), db(0.2), delta=0.1)
        self.assertAlmostEqual(db(peak(bass)), db(0.4), delta=0.1)
        self.assertLess(peak(bass[: rate // 2 - 1]), 0.001)
        with open(kept) as f:
            self.assertEqual(f.read(), before)
        self.assertEqual(sorted(f for f in os.listdir(self.work) if "-stems-" in f), sorted(stay))
        self.assertTrue(s.quit)

    def test_stems_need_a_project_in_step(self):
        self.sound("theme", tone(1.0), content="c9")
        self.sound("theme_drums", tone(1.0))
        self.run_tool("render_stems", "stems.lua", {"asset": "theme", "assets": ["theme_drums"], "tracks": ["Drums"]})
        self.assertIn("Edit in REAPER", self.said()["problem"])

    def test_stems_refuse_a_missing_sound_file(self):
        self.open_edit("c1", sound=tone(1.0, amp=0.3))
        self.write_song()
        os.unlink(os.path.join(self.work, "theme-media", "bass.wav"))
        self.objects = []
        self.sound("theme", tone(1.0, amp=0.3), content="c1")
        self.sound("theme_drums", tone(1.0))
        self.run_tool("render_stems", "stems.lua", {"asset": "theme", "assets": ["theme_drums"], "tracks": ["Drums"]})
        self.assertIn('track "Bass" uses a sound file that is missing', self.said()["problem"])
        self.assertFalse(self.has_back("theme_drums"))

    def test_stems_name_a_missing_track(self):
        self.open_edit("c1")
        self.objects = []
        self.sound("theme", tone(1.0), content="c1")
        self.sound("theme_drums", tone(1.0))
        self.run_tool("render_stems", "stems.lua", {"asset": "theme", "assets": ["theme_drums"], "tracks": ["Drums"]})
        self.assertIn('no track named "Drums"', self.said()["problem"])


@unittest.skipUnless(lua54, NEEDS_LUPA)
class Helpers(unittest.TestCase):
    def setUp(self):
        self.lua = lua54.LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().SCRIPT_PATH = os.path.join(SCRIPTS, "trim.lua")
        with open(STANDIN) as f:
            self.lua.execute(f.read())
        self.J = self.lua.eval(f"dofile({json.dumps(os.path.join(SCRIPTS, 'cashel_job.lua'))})")

    def ok(self, text):
        return self.lua.eval("function(J, t) local ok, v = pcall(J.decode, t) return ok end")(self.J, text)

    def test_strict(self):
        for text in ['{"a":[1,2.5,-3e2,true,false,null,"x\\u00e9\\ud83d\\ude00"]}', "[]", "{}", ' "\\n" ']:
            self.assertTrue(self.ok(text), text)
        for text in ['{"a":1,"a":2}', "[1,]", "{'a':1}", "01", "1.", '"\x01"', '"\\ud800"', "[1] x", "nan",
                     '"\\x"', "[" * 40 + "]" * 40, b'"\xff"']:
            self.assertFalse(self.ok(text), text)

    def test_round_trip(self):
        enc = self.lua.eval('function(J) return J.encode({ says = "a\\"b\\n\\1é" }) end')(self.J)
        self.assertEqual(json.loads(enc), {"says": 'a"b\n\x01é'})

    def test_hash_tells_texts_apart(self):
        h = self.lua.eval("function(J, t) return J.hash(t) end")
        self.assertEqual(h(self.J, "abc"), h(self.J, "abc"))
        self.assertNotEqual(h(self.J, "abc"), h(self.J, "abd"))
        # The 64-bit FNV-1a of an empty text and of "a".
        self.assertEqual(h(self.J, ""), "cbf29ce484222325")
        self.assertEqual(h(self.J, "a"), "af63dc4c8601ec8c")

    def test_a_file_is_fingerprinted_a_block_at_a_time(self):
        base = tempfile.mkdtemp(prefix="reaper-bridge-")
        try:
            path = os.path.join(base, "big.rpp")
            data = bytes((n * 7 + n // 251) % 256 for n in range(1024 * 1024 + 13))
            with open(path, "wb") as f:
                f.write(data)
            hash_file = self.lua.eval("function(J, p) return J.hash_file(p) end")
            text_hash = self.lua.eval("function(J, t) return J.hash(t) end")
            self.assertEqual(hash_file(self.J, path), text_hash(self.J, data))
            with open(path, "r+b") as f:
                f.seek(1024 * 1024 + 5)
                f.write(b"\xff")
            self.assertNotEqual(hash_file(self.J, path), text_hash(self.J, data))
            # Gone is false; there but unreadable is nil.
            self.assertIs(hash_file(self.J, os.path.join(base, "none.rpp")), False)
            self.lua.globals().STANDIN.locked[path] = True
            self.assertEqual(tuple(hash_file(self.J, path)), (None, "unreadable"))
            # A read that fails part way through is unreadable too, not
            # the end of the file.
            failing = self.lua.eval("""function(J, p)
                local open = io.open
                io.open = function(path, mode)
                  if path ~= p then return open(path, mode) end
                  local reads = 0
                  return { close = function() end, read = function()
                    reads = reads + 1
                    if reads == 1 then return "<REAPER_PROJECT" end
                    return nil, path .. ": Input/output error", 5
                  end }
                end
                local hash, why = J.hash_file(p)
                io.open = open
                return hash, why
            end""")
            self.assertEqual(tuple(failing(self.J, os.path.join(base, "synced.rpp"))), (None, "unreadable"))
        finally:
            shutil.rmtree(base)

    def test_a_listing_says_when_a_folder_holds_more_than_it_reads(self):
        base = tempfile.mkdtemp(prefix="reaper-bridge-")
        try:
            g = self.lua.globals()
            g.LIST_FILES = lambda p: self.lua.table_from(
                sorted(n for n in os.listdir(p) if os.path.isfile(os.path.join(p, n))))
            g.LIST_DIRS = lambda p: self.lua.table_from(
                sorted(n for n in os.listdir(p) if os.path.isdir(os.path.join(p, n))))
            listing = self.lua.eval(
                "function(J, f, most, folders) local names, all = J.list(f, most, folders) "
                "return table.concat(names, ','), all end")
            for n in range(3):
                open(os.path.join(base, f"f{n}"), "w").close()
                os.mkdir(os.path.join(base, f"d{n}"))
            self.assertEqual(tuple(listing(self.J, base, 3)), ("f0,f1,f2", True))
            self.assertEqual(tuple(listing(self.J, base, 3, True)), ("d0,d1,d2", True))
            open(os.path.join(base, "f3"), "w").close()
            self.assertEqual(tuple(listing(self.J, base, 3)), ("f0,f1,f2", False))
            self.assertEqual(tuple(listing(self.J, base, 4)), ("f0,f1,f2,f3", True))
            self.assertEqual(self.J.MOST_NAMES, 65536)
        finally:
            shutil.rmtree(base)

    def test_a_call_gives_up_well_inside_the_time_studio_allows(self):
        # A call that runs out of its own time says so and changes nothing,
        # with time to spare before Studio would stop REAPER itself.
        with open(os.path.join(SCRIPTS, "bridge.json")) as f:
            seconds = json.load(f)["seconds"]
        self.assertLessEqual(self.J.SECONDS + 30, seconds)


if __name__ == "__main__":
    unittest.main()
