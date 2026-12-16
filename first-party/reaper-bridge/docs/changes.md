# Changes

## 1.0.0

- Added Edit in REAPER, with a linked project that sends its master mix back on each save.
- Added background trimming, normalising to a peak or a loudness, seamless loops with a crossfade that keeps the level even, variations and stems.
- Trim, normalise, loops and variations measure what REAPER renders and put its level right, or change nothing if they can't. Variations that are pitched or sped up are checked only to stay under full scale, since a change of pitch or speed moves the peak.
