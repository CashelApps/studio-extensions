# Make variations in REAPER

The assistant can fill copies of a sound with variations, so a footstep, a hit or a pickup doesn't sound the same each time. Ask it for variations of a sound in Assets. It makes the copies in the game first, then this background tool renders each one from the original in REAPER. The original stays as it is, and every copy changes in one undoable change.

- Each copy is pitched up or down, keeping its length, by up to `pitch` semitones (2 by default). It plays faster or slower by up to `speed` percent (0 by default), which also moves its pitch, and is made louder or quieter by up to `volume` decibels (2 by default). The tool measures each copy as REAPER renders it and turns down any that would pass full scale, since a change of pitch or speed can raise the peak. A copy that is only made louder or quieter comes out at exactly that level.
- The settings spread evenly between the ranges, half up and half down, so no two copies are the same. The tool reports each copy's settings.
- Up to 15 copies come from one call, and at most 20 minutes of sound, counting the original and every copy. Use them together in a sound event, which picks one each time it plays and can vary each play a little more.

```cashel-call
{
  "tool": "make_variations",
  "arguments": { "asset": "footstep", "assets": ["footstep_2", "footstep_3", "footstep_4"], "pitch": 1.5 },
  "socket": "assistant.commands",
  "expect": { "says": "variations" }
}
```
