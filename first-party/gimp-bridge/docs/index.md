# Bridge for GIMP

Use GIMP, the free image editor, to edit a picture, tile set or sprite sheet from desktop Studio, or to resize it, filter it or cut it out without opening a window. The bridge works with PNGs and runs on your own computer.

1. Install GIMP 3.0 or newer from [gimp.org](https://www.gimp.org/downloads/), Flatpak or your system's packages. GIMP 2.10 will not work: its Python scripting is too old for these scripts. On Linux, a GIMP installed as a Snap cannot see Studio's job folder, so use another one.
2. In Customize, add Bridge for GIMP and review its access to your game and the editor. If Studio cannot find GIMP, choose your installed program there. If Studio cannot add the plugin at all, update Studio first: the bridge needs a recent release.
3. Switch the plugin on for the game.
4. In Assets, choose the picture you want to change.

[Edit in GIMP](edit.md) opens the picture in a GIMP window and keeps a layered working file. [Make smaller in GIMP](resize.md) halves the picture and [Cut out in GIMP](tidy.md) clears its plain background and trims it. They run in the background and finish in a few seconds. Ask the assistant for other sizes, for [filters](filter.md) such as blur or brightness, or to cut a picture to fewer colours. Each update changes every use of that asset as one change you can undo. Duplicate the asset first if you need a variant.

The plugin and GIMP run only in desktop Studio. Keep a backup of important layered files. See the [changes](changes.md) and the [tool reference](REFERENCE.md).

GIMP is made by the GIMP team and released under the GNU General Public License. This plugin is made by Cashel. It is not made, endorsed or supported by the GIMP team, and it includes no part of GIMP.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the poster in GIMP."
- "Make the tree picture fit 256 by 256."
- "Blur the sky a little."
- "Cut the flower out of its white background."
