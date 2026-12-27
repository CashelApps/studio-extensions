# Bridge for Krita

Use Krita to work on a game's textures and sprites in the desktop Studio. Open a picture in Krita and save to send it back, or let a tool build layers, put on a filter, lay out animation frames or make a repeating tile in the background. Each result comes back to the same asset as one change, which Undo in Studio takes back.

Krita is a trademark of the Stichting Krita Foundation. This plugin is made by Cashel. It is not made, endorsed or supported by the Krita Foundation, and it does not include Krita.

1. Get Krita 5.2 or newer from [Krita's download page](https://krita.org/en/download/) and install it in its usual place. Krita is free.
2. In Customize, add Bridge for Krita and review what it reaches. It looks for two programs, Krita itself and Krita's script runner, `kritarunner`, which comes with it. If Studio cannot find one, choose your installed program there.
3. Switch the plugin on for the game.
4. In Assets, select the picture you want to change.

## The tools

- [Edit in Krita](edit.md) opens the picture in Krita. Each save there updates the asset.
- [Make a tile](tile.md) blends a texture's edges so it repeats with no seam.
- [Put on a filter](filter.md) blurs, sharpens, recolours, pixelates and more, or makes a normal map.
- [Build layers](layers.md) lays colours and other pictures over a picture, and keeps the layers for the next change.
- [Animation to sheet](animation.md) turns an animation drawn on Krita's timeline into a sprite sheet that plays.
- [Cut frames](frames.md) takes single frames of a sprite sheet out as pictures of their own.

Each update affects every use of that asset. Duplicate the asset first if you need a version alongside the original.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the hero in Krita."
- "Make the grass repeat with no seam."
- "Put moss over the stone wall, and darken it a little."
- "Turn the walk I drew in Krita into a sprite sheet."

For the last one, give the full path of your Krita file.

## What to expect

- A background job runs in Krita's script runner and opens no window. It works while Krita is open, and most take a second or two. The first one takes longer, because the script runner then makes a folder of its own for brushes and settings, about 85 MB on Linux.
- A background call has five minutes. If it runs longer it is stopped and nothing changes.
- Pictures go to Krita and come back as PNG files. If the picture came in larger than the game keeps it, Krita gets your own original. A tool takes pictures of up to 67 million pixels, such as 8192 x 8192, and Studio fits what comes back to the size the game keeps.
- If you use Krita's AppImage on Linux, Studio can open Krita but can't reach its script runner. Use your distribution's Krita package for the background tools.

The editor and the plugin run only in the desktop Studio. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).
