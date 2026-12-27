---
name: magicavoxel-bridge
description: Help a builder edit a Studio voxel model in MagicaVoxel and bring each save back to the same asset.
---

# Bridge for MagicaVoxel

Use this desktop plugin when the builder asks to edit a voxel model in MagicaVoxel. It needs their own copy of MagicaVoxel on macOS or Windows and permission in Customize. MagicaVoxel has no Linux version, so the bridge cannot run on Linux. Check that the plugin is on for this game. If Studio cannot find MagicaVoxel, explain how to choose the program in Customize. Never bypass a permission request or install software.

## Bring a model in

A `.vox` file the builder saved in MagicaVoxel comes in through Studio's own import, with or without this plugin. It becomes a model the game draws, and Studio keeps the `.vox` file beside it for later edits.

- Each voxel is 10 cm across, so a 32-voxel model is 3.2 m wide. Studio reports the size. Scale the object to change it rather than asking for a new file.
- The model is centred with its lowest voxel on the ground. Palette colours become its colours. Metal, glass and glowing materials come in as near matches. Cloud materials come in as plain colour.
- Hidden objects and layers are left out, and an animated model comes in at its first frame. Read the notes Studio gives on import and pass them on.

## Open the editor

Use one model per call. When an asset button supplies the model, omit the `asset` argument. Otherwise call `edit_in_magicavoxel` with `{"asset":"crate"}`, using the exact asset ID. If several assets match, ask which one the builder means. It opens a window, so only call it when the builder wants to work in MagicaVoxel.

- Only a model that came in as a `.vox` file can be opened. A GLB or OBJ model cannot be turned back into voxels. Say so and suggest building it in MagicaVoxel and importing the `.vox` file.
- The game keeps the same asset ID, so every use changes. For a variant, duplicate the asset first.
- Never change, rescale or replace the model in Studio, or open a second window on it, while the builder is editing.

## Check the result

- Each save of the opened file comes back as one change that Undo reverses. **Save As** makes a separate copy that Studio does not bring back. Ask the builder to pick a folder of their own for it, and to close MagicaVoxel before Studio, since a save made after Studio has closed doesn't reach the game.
- If Studio or another window changed the model, a save from the older window is refused and the game is left alone. A model that is too large is refused too. Ask the builder to save with **Save As** in a folder of their own before they close MagicaVoxel, since some versions of Studio remove a save they refused. Then they can close MagicaVoxel and reopen the current model, or import the separate file as a new asset.
- Confirm Studio accepted the update before reporting success. Check the new size and look in the game.
