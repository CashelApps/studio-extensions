# Trim silence in REAPER

Choose **Trim silence in REAPER** on a sound in Assets. The background tool cuts the quiet part at the start and the end, keeps a little of it either side, and fades each cut so the sound starts and ends cleanly. It reports what it kept. Studio imports the result into the same asset, where Undo reverses the change.

- `silence_db` sets what counts as quiet, from -90 to -10 dB. The default, -50 dB, suits most effects recorded in a quiet room. Raise it, to -40 for example, for a recording with background hiss.
- `pad` keeps that many seconds of the quiet part before and after the sound, 0.01 by default. `fade` sets the fade at each cut, 0.005 seconds by default.
- For one sound, `start` and `end` keep exactly the part between two times, in seconds. Times that cover the whole sound leave it as it is.
- Several sounds can be trimmed in one call with `assets`. A sound with no quiet start or end is left as it is, and a sound that is quiet all through is refused.
- The tool checks that the trimmed sound comes out of REAPER at the level it went in, to within 0.1 dB, and changes nothing if it can't.

```cashel-call
{
  "tool": "trim_sound",
  "arguments": { "asset": "door_slam", "silence_db": -45 },
  "socket": "assistant.commands",
  "expect": { "says": "kept" }
}
```
