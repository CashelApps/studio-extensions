# Make variations in Audacity

The assistant can fill copies of a sound with variations, so a footstep, a hit or a pickup doesn't sound the same each time. Ask it for variations of a sound in Assets. It makes the copies in the game first, then this tool makes each one from the original in Audacity. The original stays as it is, and every copy changes in one undoable change.

- Each copy is pitched up or down, keeping its length, by up to `pitch` semitones (2 by default). It plays faster or slower by up to `speed` percent (0 by default), which also moves its pitch, and is made louder or quieter by up to `volume` decibels (2 by default).
- The settings spread evenly between the ranges, half up and half down, so no two copies are the same. The tool reports each copy's settings.
- A copy that would pass full scale is turned down until it doesn't, and the tool says so.
- Up to 15 copies come from one call. Use them together in a sound event, which picks one each time it plays and can vary each play a little more.

```cashel-call
{
  "tool": "make_variations",
  "arguments": { "asset": "footstep", "assets": ["footstep_2", "footstep_3", "footstep_4"], "pitch": 1.5 },
  "socket": "assistant.commands",
  "expect": { "says": "variations" }
}
```
