# Bridge for MagicaVoxel

Use MagicaVoxel to edit a voxel model in the desktop Studio. The bridge works with MagicaVoxel (`.vox`) files and runs locally on your computer.

1. Download MagicaVoxel for macOS or Windows from [its website](https://ephtracy.github.io/). Unzip it into Applications on a Mac, or into Program Files on Windows. Studio doesn't look for programs in your Downloads or on your Desktop, so if you keep it somewhere else, select it in Customize. There is no Linux version, so the bridge does not run on Linux.
2. In Customize, add Bridge for MagicaVoxel and review its access to your game and the editor. If Studio cannot find MagicaVoxel, select the program there.
3. Switch the plugin on for the game.
4. Bring your model in: in Assets, import the `.vox` file you saved in MagicaVoxel. It comes in as a model the game can draw, and Studio keeps the `.vox` file beside it.
5. In Assets, select the model you want to change and choose [Edit in MagicaVoxel](edit.md).

Importing a `.vox` file works without the plugin. The plugin adds the round trip: open, save, and see the change in the game.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the crate in MagicaVoxel."
- "Did my last save come back?"
- "How big is the castle in the game?"

The assistant can't edit voxels in MagicaVoxel for you. It opens the model, and you make the changes.

## What comes in

- Each voxel is 10 cm across. A 32-voxel model is 3.2 m wide. Scale the object in the game to change its size.
- The model is centred, with its lowest voxel on the ground.
- Palette colours become the model's colours. Metal, glass and glowing materials come in as near matches. Cloud materials come in as plain colour, and Studio says so.
- Hidden objects and hidden layers are left out. An animated model comes in at its first frame.
- A model with very many objects or parts is joined into one, and Studio says so.

Each update affects every use of that asset. Duplicate the asset first if you need a variant.

The editor and the plugin run only in desktop Studio. Keep a backup of important `.vox` files. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).

This plugin is not made, endorsed or supported by MagicaVoxel's maker.
