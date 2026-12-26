# Make a loop in REAPER

Choose **Make a loop in REAPER** on a sound in Assets. The background tool blends the last part of the sound into its start with a crossfade, so the end runs straight on into the beginning without a click or a gap. It first measures how alike the two parts are and blends them to keep the level even: sounds that change all the time, such as wind, rain or a crowd, at equal power, and steady ones, such as a hum or a tone, at equal gain, so the middle of the blend is neither louder nor quieter. A steady offset in the sound, the same at both ends, doesn't count as alike. The result is shorter by the length of the crossfade. Studio imports it into the same asset, where Undo reverses the change.

- `crossfade` sets the blend in seconds, 0.25 by default and at most a third of the part that loops. Use a longer one, 1 to 2 seconds, for wind, rain or a room's hum, and a short one for a rhythmic sound.
- For one sound, `start` and `end` choose the part that loops, in seconds. Leave them out to loop the whole sound.
- A steady sound whose end and start are out of step, so that one rises as the other falls, dips in the middle of the blend, and no crossfade can stop that. The tool measures this and says so. Undo the change in Studio, then loop it again with `end` or `start` moved by part of one cycle of its tone, at most half a cycle: 5 ms for a 100 Hz hum. Undo takes back every sound the call looped, so if it looped several, loop that one on its own and the others again as before. The tool never moves them itself, so a loop cut to the beat stays on the beat.
- If the blend would pass full scale, which can happen when the peaks of a loud sound meet in it, the whole loop is turned down just enough, and the tool says by how much.
- For music with a beat, loop on whole bars with Edit in REAPER instead, so the beat stays even.
- Set the sound to loop where the game plays it, for example with its sound event's looping.

```cashel-call
{
  "tool": "make_loop",
  "arguments": { "asset": "wind", "crossfade": 1.5 },
  "socket": "assistant.commands",
  "expect": { "says": "loops every" }
}
```
