# Bridge for REAPER

Use REAPER to work on a game's sounds and music in the desktop Studio. Open a sound in a linked REAPER project and save to send it back, or let a tool trim, normalise, loop, vary or split music into stems in the background. Each result comes back to the same asset as one change, which Undo in Studio takes back.

REAPER is a trademark of Cockos Incorporated. This plugin is made by Cashel. It is not made, endorsed or supported by Cockos, and it does not include REAPER.

1. Get REAPER 7 or newer from [REAPER's download page](https://www.reaper.fm/download.php) and install it in its usual place. REAPER is paid software with an evaluation period. Each person who uses the bridge needs their own REAPER licence, and uses REAPER as that licence allows. REAPER 7 is the oldest version the bridge takes: its scripts were written for REAPER 7's scripting, and older versions may lack parts they use.
2. In Customize, add Bridge for REAPER and review what it reaches. If Studio cannot find REAPER, choose your installed program there.
3. Switch the plugin on for the game.
4. In Assets, select the sound or music you want to change.

## The tools

- [Edit in REAPER](edit.md) opens the sound in a project linked to Studio. Each save sends its mix back.
- [Trim silence](trim.md) cuts the quiet start and end, or keeps the part between two times.
- [Normalise](normalise.md) sets the loudest peak, or how loud the sound is overall in LUFS.
- [Make a loop](loop.md) crossfades the end into the start, keeping the level even, so the sound repeats without a click.
- [Make variations](variations.md) fills copies of a sound with higher, lower, faster, slower, louder and quieter versions.
- [Render stems](stems.md) renders chosen tracks of a music's REAPER project into copies of the music that the assistant makes first.

Each update affects every use of that asset. Duplicate the asset first if you need a version alongside the original.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the theme music in REAPER."
- "Set all the footsteps to the same loudness."
- "Make the wind loop without a click."
- "Split the theme into drums and melody stems."

For stems, the assistant needs the names of your tracks in the project that Edit in REAPER opened.

## What to expect

- A background job starts REAPER, works in a project of its own in Studio's job folder, renders the result and closes REAPER again. Its window may show for a moment. If REAPER shows a window of its own as it starts, such as its evaluation reminder, the job may wait until you close it. If REAPER can't read the job Studio hands it, for example when it isn't allowed into Studio's folder, it says so on screen and stays open, and the call ends with nothing changed when its five minutes are up.
- A background call has five minutes. The scripts check the time between sounds and stop, changing nothing, once four minutes have passed. So send at most 20 minutes of sound in one call, counting every sound it names, such as the source and each copy for variations or stems, and less at a high sample rate. Each sound file can be up to 128 MB.
- Sounds go to REAPER and come back as WAV files. A background job renders each sound at its own sample rate and number of channels.
- What comes back is kept the way the game keeps that asset. A sound or music kept as it is comes back as REAPER rendered it. Otherwise Studio makes the game's own smaller version from it, as it does for a file you bring into Assets, and Studio's usual limits on length apply.
- If you have REAPER keep timestamped project backups in a folder of your own, rather than beside each project, the background jobs' working projects are backed up there too, and the bridge can't clear them. Delete those copies there, or keep backups beside each project, where they go when the job ends.
- Each job starts its own REAPER. If your audio device works with only one program at a time, close REAPER before using the tools.
- On Linux, use Edit in REAPER. The background tools need a screen, which Studio does not give a hidden program there yet.

The editor and the plugin run only in the desktop Studio. Keep a backup of important REAPER projects. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).
