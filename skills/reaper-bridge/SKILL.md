---
name: reaper-bridge
description: Help a builder edit a game's sound or music in REAPER, or trim, normalise, loop, vary or split music into stems in the background with Bridge for REAPER.
---

# Bridge for REAPER

Use this desktop plugin when the builder asks for REAPER, or for trimming, normalising, looping, variations or stems of a sound or music already in the game. It needs their own licensed REAPER 7 or newer and their permission in Customize. Check that the plugin is on for this game. If Studio cannot find REAPER, explain how to choose the installed program in Customize. Never bypass a permission request or install software. REAPER is a trademark of Cockos Incorporated; this plugin is made by Cashel, not by Cockos.

## Choose the work

Find the exact sound or music asset ID in the game's assets. A button on an asset already supplies it, so leave out `asset` then. If several assets match, ask which one the builder means before changing it. The game keeps the same asset ID, so every use changes. For a version alongside the original, work on a copy.

- **Edit:** call `edit_in_reaper` with `{"asset":"theme"}` only when the builder wants to work in REAPER. It opens a window, and each save there sends the mix back. Tell them to save before closing: a save made as REAPER closes goes only the next time they open the sound with Edit in REAPER, and only if the sound hasn't changed in Studio since. Studio must stay open too. Never change the same sound in Studio while it is open: Studio then refuses the next save from REAPER and says so, and the builder's work stays in the REAPER project. If the tool says the sound is still open in another REAPER window, ask them to go on there or close it.
- **Trim:** `trim_sound` cuts quiet starts and ends from one sound or several (`assets`). Raise `silence_db` from -50 to about -40 for a hissy recording. Use `start` and `end`, in seconds, for one sound to keep an exact part.
- **Normalise:** `normalise_sound` sets the peak (`"to":"peak"`, `level` -1 dB by default). To make a set of longer sounds even, such as music, ambience or dialogue, normalise them together by loudness, such as `{"assets":["forest_ambience","cave_ambience"],"to":"loudness","level":-18}`. Keep one loudness for each set of similar sounds. Loudness needs at least 0.4 seconds of sound, so normalise short sounds such as footsteps to a peak.
- **Loop:** `make_loop` crossfades the end into the start, keeping the level even for changing sounds such as wind and steady ones such as a hum, 0.25 seconds by default and at most a third of the part that loops. A blend that would pass full scale turns the loop down, and the tool says by how much. If it says a steady sound's end and start are out of step, so the blend dips, undo that change and loop it again with `end` or `start` moved by part of one cycle of its tone, at most half a cycle (5 ms for a 100 Hz hum). Undo takes back every sound in that call, so loop that sound on its own and loop the others again as before. Use 1 to 2 seconds for ambience such as wind or rain. Then set the sound to loop where the game plays it.
- **Variations:** first make each copy with the `set_asset` edit: a new asset ID and the original's whole record with a new name, keeping its `kind`, `content` and `provenance`. Then call `make_variations` with `{"asset":"footstep","assets":["footstep_2","footstep_3"]}`. Pitch spreads within ±2 semitones and volume within ±2 dB by default; add `speed` (percent) for tape-style changes. A copy that would pass full scale is turned down, and the report gives each copy's real volume. Put the original and its copies in one sound event's choices so each play picks one.
- **Stems:** only for music the builder has built in Edit in REAPER with separate, named tracks and saved. A background tool can only change sounds that exist, so make one copy of the music per stem with `set_asset` first, then call `render_stems` with `{"asset":"battle_theme","assets":["battle_drums","battle_bass"],"tracks":["Drums","Bass"]}`. Ask for the track names if you don't know them. Every stem has the music's full length, so they line up when played together. REAPER leaves out an effect whose plugin is missing or unlicensed without saying so: ask the builder to listen to each stem.

Each call takes up to 16 sounds and has five minutes. It changes nothing if it would run longer, so send at most 20 minutes of sound in one call, counting every sound it names: the source and each copy for variations and stems. Split a bigger batch into several calls. One call is one undoable change, however many sounds it updates.

What comes back is kept the way the game keeps that asset: as REAPER rendered it for a sound kept as it is, and otherwise as the game's own smaller version. Don't promise the builder stereo or a particular bit depth in the game.

## Check the result

- Read what the tool reports: the times kept, the new peak or loudness, the loop's length, each variation's settings or each stem's track. Report it plainly.
- A refusal says what to change: a silent sound, times outside the sound, a sound too short for loudness, a crossfade too long, a copy listed twice, a track name that matches none or several, too much sound for one call, or a REAPER project that doesn't match the music in Studio. Fix that and try once more rather than repeating the same call.
- A background job opens REAPER briefly. If REAPER shows a window of its own as it starts, such as its evaluation reminder, the job may wait until the builder closes it. On Linux only Edit in REAPER works for now.
- Confirm Studio accepted the update before reporting success. Undo in Studio reverses an accepted change and leaves REAPER's projects alone.
