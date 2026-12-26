---
name: spine-bridge
description: Bring a Spine character's chosen skin, bones and animations into a 2D Studio game. Import one export or update the same sprites as the artist exports.
---

# Bridge for Spine

Use this desktop plugin for a person bringing their own Spine art into an open game. Check that the game has the plugin enabled, that the person has a licensed Spine editor and that Studio can run their Python 3.10 or newer. They review access and choose Python in Customize. Never install software or bypass an approval.

Find the exact picture ID and check which placed 2D sprites use it. Work with one PNG. Explain that the picture, rig and starting animation change together for every sprite using it. Duplicate the picture and assign it to just the requested character if other users of the picture should stay unchanged.

## Choose the tool

- For ongoing artwork, use **Watch Spine exports** or `watch_spine` with `{"asset":"kite"}`. Give the artist the working folder Studio reports. Wait for `WATCHING.txt`. A new watch skips the old files and waits for a new JSON export.
- For an existing export or to change skin, choose **Import Spine export** or `import_spine` with `{"asset":"kite","skin":"red","animation":"flap","pixels_per_tile":100}`. It stops this picture's watch. Restart the watch with the same choices if the artist wants updates.
- The options apply to both tools. A button on the picture supplies its ID. Use exact skin and animation names. By default the skin is `default` if available or the first exported skin, and playback starts with the first exported animation. At 100 pixels per tile a 200-pixel character stands two tiles tall.

## Guide the artist

Have the artist open Spine separately. If needed, copy `Studio Source.png` into the project's images folder. Keep the project and original art elsewhere. For picture ID `kite`, export `kite.json` with animations, `kite.png` and `kite.atlas` to the reported folder. Use one straight-alpha PNG page, with rotation, whitespace stripping and indexes off. One unpacked image can use the whole PNG without an atlas. Export JSON again after each change.

Use Spine 3.8 or 4.x standard JSON. Include visible regions or meshes in the setup pose, up to four weights per vertex, and ordinary bone rotation, translation and scale keys. Use matching curves for both axes. Simplify complex rigs in a separate copy. The bridge reads one skin and all supported animations at a time. It cannot run constraints or animated slot changes.

## Verify and stop

Check `Status.txt` for export problems and confirm the change in Studio. A watch starting or a file being sent does not prove the sprite plays. Check the requested skin and movement in the game before reporting success. Export a changed pose to verify updates. If Studio reports a conflicting edit, resolve which version the person wants before another import.

Delete `WATCHING.txt` to stop watching, or let the watch expire after eight hours. Undo in Studio reverses one accepted export. It leaves the artist's files on this computer.

The asset button supplies the selected ID. Use the assistant for optional settings. When calling the assistant tool, also supply the open game's ID as `game`. An assistant watch lasts only for its active game request. Start the watch from Assets for a longer session.
