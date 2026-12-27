# Bridge for Aseprite

Use Aseprite to edit a picture, tile set or sprite sheet in the desktop Studio, or have the assistant draw and animate pixel art through it. The bridge works with PNGs and their frame data and runs locally on your computer.

1. Install Aseprite 1.3 or newer from [Aseprite](https://www.aseprite.org/) or Steam.
2. In Customize, add Bridge for Aseprite and review its access to your game and the editor. If Studio cannot find Aseprite, select your installed program there.
3. Switch the plugin on for the game. If Aseprite asks about file access, check that the request concerns this job and its working files.
4. In Assets, select the picture you want to change.

[Edit in Aseprite](edit.md) opens a layered document. [Make bigger in Aseprite](scale.md) enlarges the picture in the background. [Draw in Aseprite](draw.md) draws pixels, frames and tags from words, in your open window when there is one. Each update affects every use of that asset. Duplicate the asset first if you need a variant.

## Animations

A picture cut into animation frames travels with its frame data: where each frame sits on the sheet, how long it shows, and its tags and slices. In Aseprite it opens as those frames. When you save, the whole sheet comes back with its data, and each tag becomes an animation of the objects that show the picture, played by its name, with its direction (forward, reverse or ping-pong), its repeat count and each frame's own time. Pixel art stays sharp: frames are copied exactly, an indexed picture keeps its palette, and the game draws sprites without smoothing.

The editor and the plugin run only in desktop Studio. Keep a backup of important layered files. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).

Aseprite is made by Igara Studio S.A. This plugin is made by Cashel and is not made, endorsed or supported by Igara Studio.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the hero in Aseprite."
- "Draw a green slime that bounces in four frames, and tag them as its idle animation."
- "Make the coin sheet twice as big."
