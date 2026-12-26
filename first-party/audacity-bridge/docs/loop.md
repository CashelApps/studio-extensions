# Make a loop in Audacity

Choose **Make a loop in Audacity** on a sound in Assets. The tool blends the last part of the sound into its start, so the end runs straight on into the beginning without a click or a gap. The result is shorter by the length of the blend. Studio imports it into the same asset, where Undo reverses the change.

- `crossfade` sets the blend in seconds, 0.25 by default and at most a third of the part that loops. Use a longer one, 1 to 2 seconds, for wind, rain or a crowd, and a short one for a rhythmic sound.
- `kind` keeps the blend as loud as the rest. `changing`, the default, suits sounds that change all the time, such as wind, rain, a crowd or music. `steady` suits a hum, an engine at one speed or a held tone, which would swell in the middle of the blend otherwise.
- A steady tone can still dip in the blend when its end and start are out of step, one rising as the other falls. Undo the change, then loop it again with `end` moved by a few milliseconds, at most half a cycle of the tone: 5 ms for a 100 Hz hum.
- For one sound, `start` and `end` choose the part that loops, in seconds.
- If the blend would pass full scale, the whole loop is turned down just enough, and the tool says so.
- For music with a beat, choose `start` and `end` on whole bars so the beat stays even. The blend comes off the loop's length, so add its length to `end`.
- Set the sound to loop where the game plays it, for example with its sound event's looping.

```cashel-call
{
  "tool": "make_loop",
  "arguments": { "asset": "wind", "crossfade": 1.5 },
  "socket": "assistant.commands",
  "expect": { "says": "loops every" }
}
```
