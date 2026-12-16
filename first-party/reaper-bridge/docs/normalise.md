# Normalise in REAPER

Choose **Normalise in REAPER** on a sound in Assets. The background tool changes the sound's volume so its loudest peak reaches -1 dB. Studio imports the result into the same asset, where Undo reverses the change.

- `to` is `peak` (the default) or `loudness`. A peak level, from -40 to 0 dB, sets the loudest sample. A loudness, from -40 to -5 LUFS, sets how loud the sound seems overall, which keeps a set of sounds even with one another.
- For loudness the default is -16 LUFS. The result is held under -1 dB true peak so it never clips. When that stops it reaching the level asked, the tool says so.
- The tool measures what REAPER rendered and reports the new peak. Several sounds can share one level with `assets`. A silent sound is refused.

```cashel-call
{
  "tool": "normalise_sound",
  "arguments": { "assets": ["step_grass", "step_stone"], "to": "loudness", "level": -18 },
  "socket": "assistant.commands",
  "expect": { "says": "LUFS" }
}
```
