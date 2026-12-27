# Bridge for LDtk

Use LDtk, the free level editor, to make and change 2D levels for a desktop Studio game. The bridge works with the LDtk projects a level came in as, `.ldtk`, and runs locally on your computer.

1. Install LDtk 1.5.3 or newer from [ldtk.io](https://ldtk.io/) or Steam. Studio may refuse a save from an older one.
2. In Customize, add Bridge for LDtk and review its access to your game and the editor. If Studio cannot find LDtk, for example an AppImage on Linux, select your installed program there.
3. Switch the plugin on for the game.
4. Bring your project into Studio from its folder, with its tileset pictures beside it. Each level comes in as tile maps with their layers, IntGrid collision, entities and start points.

[Edit in LDtk](edit.md) opens the project for you to work on. Each save comes back to the same level as one change that Undo in Studio takes back.

The editor and the plugin run only in desktop Studio. Bridge for LDtk is made by Cashel. LDtk is a separate program, not made, endorsed or supported by Cashel. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the cave level in LDtk."
- "Did my last save come back?"
- "How do I mark where the player starts?"

LDtk runs no scripts, so the assistant can't draw in it. It can tell you what to change there, or build that part of the level in Studio instead.
