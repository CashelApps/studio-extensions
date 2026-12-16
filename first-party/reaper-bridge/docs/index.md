# Bridge for REAPER

Use REAPER to work on a game's sounds and music in the desktop Studio. Open a sound in a linked REAPER project and save to send it back, or let a tool trim, normalise, loop, vary or split music into stems in the background. Each result comes back to the same asset as one change, which Undo in Studio takes back.

REAPER is a trademark of Cockos Incorporated. This plugin is made by Cashel. It is not made, endorsed or supported by Cockos, and it does not include REAPER.

1. Get REAPER 7 or newer from [REAPER's download page](https://www.reaper.fm/download.php) and install it in its usual place. REAPER is paid software with an evaluation period: use it as its licence allows.
2. In Customize, add Bridge for REAPER and review what it reaches. If Studio cannot find REAPER, choose your installed program there.
3. Switch the plugin on for the game.
4. In Assets, select the sound or music you want to change.

## The tools

- [Edit in REAPER](edit.md) opens the sound in a project linked to Studio. Each save sends its mix back.
- [Trim silence](trim.md) cuts the quiet start and end, or keeps the part between two times.
- [Normalise](normalise.md) sets the loudest peak, or how loud the sound is overall in LUFS.
- [Make a loop](loop.md) crossfades the end into the start so the sound repeats without a click.
- [Make variations](variations.md) fills copies of a sound with higher, lower, faster, slower, louder and quieter versions.
- [Render stems](stems.md) renders chosen tracks of a music's REAPER project into separate sounds.

Each update affects every use of that asset. Duplicate the asset first if you need a version alongside the original.

## What to expect

- A background job starts REAPER, works in a project of its own in Studio's job folder, renders the result and closes REAPER again. Its window may show for a moment. If REAPER shows its evaluation reminder when it starts, close the reminder and the job carries on.
- Sounds go to REAPER and come back as WAV files: a background job keeps each sound's sample rate and channels, and writes 24-bit samples.
- Each job starts its own REAPER. If your audio device works with only one program at a time, close REAPER before using the tools.
- On Linux, use Edit in REAPER. The background tools need a screen, which Studio does not give a hidden program there yet.

The editor and the plugin run only in the desktop Studio. Keep a backup of important REAPER projects. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).
