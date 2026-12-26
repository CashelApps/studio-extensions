# Normalise in Audacity

Choose **Normalise in Audacity** on a sound in Assets. The tool changes the sound's volume so its loudest peak reaches -1 dB. Studio imports the result into the same asset, where Undo reverses the change.

- `to` is `peak` (the default) or `loudness`. A peak level, from -40 to 0 dB, sets the loudest sample. A loudness, from -40 to -5 LUFS, sets how loud the sound seems overall, which keeps a set of longer sounds, such as music, ambience or dialogue, even with one another.
- For loudness the default is -16 LUFS. If that would take the peak past -1 dB, the tool holds the sound there instead, and says it is quieter than you asked.
- Loudness can't be measured on a sound shorter than 0.4 seconds, so the tool refuses it. Normalise short sounds, such as footsteps and clicks, to a peak instead.
- The two channels of a stereo sound move together, so its balance stays. Several sounds can share one level with `assets`. A silent sound is refused.

```cashel-call
{
  "tool": "normalise_sound",
  "arguments": { "assets": ["forest_ambience", "cave_ambience"], "to": "loudness", "level": -18 },
  "socket": "assistant.commands",
  "expect": { "says": "LUFS" }
}
```
