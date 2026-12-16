# Bridge for REAPER

Edit a game's sound or music in your own copy of REAPER, or trim, normalise, loop, vary or split it into stems in the background. The bridge works in the desktop Studio with REAPER 7 or newer. It includes Lua scripts and no copy of REAPER.

REAPER is a trademark of Cockos Incorporated. This plugin is made by Cashel and is not made, endorsed or supported by Cockos.

Start with [the setup guide](docs/index.md). [Edit in REAPER](docs/edit.md) keeps a linked project. The other tools run in the background: [trim](docs/trim.md), [normalise](docs/normalise.md), [loop](docs/loop.md), [variations](docs/variations.md) and [stems](docs/stems.md).

## Files and privacy

Studio hands the scripts a local job folder with the chosen sounds as WAV files and the tool's arguments. Background jobs work in a project of their own in that folder. The editing script keeps each sound's REAPER project, its own copy of the sound and a note naming its Studio version in the game's work folder. The scripts check the folder and file names they are given and return WAV files through Studio. They make no network requests.

Save a separate copy of important projects before replacing or clearing local game data. Undo in Studio changes the game's sound. The REAPER project and any previous copies stay on this computer.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.reaper-bridge.txt).
