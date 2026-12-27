# Bridge for Audacity

Edit a game's sound or music in your own copy of Audacity, or have it trim, normalise, loop, vary or split it into stems for you. The bridge works in the desktop Studio. Editing works with Audacity 3 and 4, and the other tools need Audacity 3 with its scripting on. It includes no copy of Audacity.

Audacity is a registered trademark of MuseCY SM Ltd. This plugin is made by Cashel and is not made, endorsed or supported by Audacity's makers.

Start with [the setup guide](docs/index.md). [Edit in Audacity](docs/edit.md) opens a sound to work on, and [Bring back from Audacity](docs/bring-back.md) fetches your mix. The other tools are [trim](docs/trim.md), [normalise](docs/normalise.md), [loop](docs/loop.md), [variations](docs/variations.md) and [stems](docs/stems.md).

## Files and privacy

Studio hands Audacity the chosen sounds as WAV files in a local job folder, and reads back the WAV files it writes there. The scripts run in Studio's safety box. They can ask Audacity only for a fixed list of commands that Studio checks, on the job's own files, and in a project you have open only for the ones that select, list and export. They make no network requests.

The `tests` folder checks the scripts' own logic against a stand-in for Audacity rather than Audacity itself. The tests need Python 3 and the lupa package, and skip with a note when lupa isn't installed.

Undo in Studio changes the game's sound. Your Audacity projects stay on this computer as you saved them.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.audacity-bridge.txt).
