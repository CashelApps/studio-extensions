# Bridge for Photoshop

Use your own Adobe Photoshop to edit a picture, tile set or sprite sheet from desktop Studio on a Mac, or to resize a set, play one of your actions, export layers as separate sprites or make a texture tile, all in the background. The bridge works with PNGs and runs on your own computer.

1. Install Photoshop 2021 or newer under your own Adobe plan. The bridge works on a Mac only for now. Photoshop on Windows is not supported yet, and there is no Photoshop for Linux.
2. In Customize, add Bridge for Photoshop and review its access to your game and the editor. If Studio cannot add the plugin at all, update Studio first: the bridge needs a recent release.
3. Switch the plugin on for the game.
4. In Assets, choose the picture you want to change.

The first time, macOS asks whether Cashel Studio may control Adobe Photoshop. Choose **Allow**. If you chose **Don't Allow**, open System Settings > Privacy & Security > Automation, find Cashel Studio and switch on Adobe Photoshop. That permission belongs to Cashel Studio and stays when you remove this plugin, so switch it off there if you no longer want it.

[Edit in Photoshop](edit.md) opens the picture as a layered working file. [Make smaller in Photoshop](resize.md) halves the picture and [Make tileable in Photoshop](tile.md) blends its edges so it repeats without seams. Ask the assistant for other sizes, to [play an action](action.md) on a set of pictures, or to [export layers as sprites](layers.md). Each update changes every use of that asset as one change you can undo. Duplicate the asset first if you need a variant.

Photoshop has no hidden mode, so it opens on screen while a background job runs, and closes again afterwards only if the job opened it and nothing else is open. Photoshop is busy until the job ends, so wait for it before you carry on there. The job works on its own copy of each picture, and puts the file you had in front back in front. Resizing, tiling and exporting layers leave your own open files as they were. An action of yours can do whatever you recorded, so [it plays](action.md) only while your other open files are saved. The plugin runs only in desktop Studio. Keep a backup of important layered files. See the [changes](changes.md) and the [tool reference](REFERENCE.md).

Adobe and Photoshop are trademarks of Adobe. This plugin is made by Cashel. It is not made, endorsed or supported by Adobe, it includes no part of Photoshop, and it does not give you a Photoshop licence.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the hero in Photoshop."
- "Make the backdrop fit 960 by 540."
- "Play my Old Paper action on every card picture."
- "Turn the Body and Hat layers of the hero into two sprites."

An action is one you recorded or added in Photoshop. Give its name and its set as Photoshop's Actions panel shows them.
