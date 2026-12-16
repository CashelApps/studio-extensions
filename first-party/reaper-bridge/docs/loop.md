# Make a loop in REAPER

Choose **Make a loop in REAPER** on a sound in Assets. The background tool blends the last part of the sound into its start with an even (linear) crossfade, so the end runs straight on into the beginning without a click or a gap. The result is shorter by the length of the crossfade. Studio imports it into the same asset, where Undo reverses the change.

- `crossfade` sets the blend in seconds, 0.25 by default and at most a third of the part that loops. Use a longer one, 1 to 2 seconds, for wind, rain or a room's hum, and a short one for a rhythmic sound.
- For one sound, `start` and `end` choose the part that loops, in seconds. Leave them out to loop the whole sound.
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
