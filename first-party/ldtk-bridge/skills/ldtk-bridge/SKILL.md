---
name: ldtk-bridge
description: Help a person make and change a 2D level in LDtk, the level editor, and bring each save back to the same Studio level as tile maps, IntGrid collision, entities and start points.
---

# Bridge for LDtk

Use this desktop plugin when the person asks for LDtk, or wants to change a level that came into Studio as an LDtk project (`.ldtk`). It requires their own copy of LDtk and permission in Customize. Check that the plugin is on for this game. If Studio cannot find LDtk, explain how to choose the installed program in Customize. Never bypass a permission request or install software.

## Choose the work

Use one level per call. When an asset button supplies the level, omit the `asset` argument. Find the level's asset id in the game's assets. If several levels match, ask which one the person means.

- To let the person draw, choose **Edit in LDtk** on the level or call `edit_in_ldtk` with `{"asset":"level"}`. It opens a window. Only open it when the person wants to work in the editor.
- LDtk runs no scripts, so this plugin cannot change the project for the person. When they ask you to change an LDtk level, say so, and offer to describe the change for them to make in LDtk, or to build that part of the level in Studio.
- To make a start point, name an entity, or give it a tag, `Start`, `Spawn`, `Player`, `PlayerStart`, `PlayerSpawn`, `SpawnPoint` or `StartPoint` (capitals, spaces and `_` don't matter), or give it a true Bool field with one of those names. A checkpoint or respawn entity is not a start point: give it another name, such as `Checkpoint`, and it comes in as a marker with its fields.
- An IntGrid layer becomes collision. An entity named or tagged `Solid`, `Collision`, `Collider`, `Wall` or `Blocked` becomes a solid box.
- Objects you add inside the level in Studio stay when LDtk saves.

## Check the result

- Ask the person to close LDtk before Studio: a save made after Studio has closed doesn't reach the game.
- Confirm Studio accepted the update before reporting success. Undo in Studio reverses the whole change.
- The LDtk project is the source. Change the level's tiles and entities in LDtk, not by editing its tile maps in Studio, or the next save from LDtk sets them back.
- A save from an older window is refused when the level changed in Studio. Ask the person to use **Save As** in a folder of their own to keep their version, since some versions of Studio remove a save they refused, then close LDtk and open the level again from Studio.
- Keep pictures and separately saved levels inside the project's folder. Studio brings back at most 128 files and 64 MB.
- Tileset pictures must be PNG or JPEG files. Studio refuses any other kind.
- Studio refuses a project or level file holding anything a current LDtk doesn't write, and says where. Ask the person to open the project in a current LDtk, save it again and bring it again.
- Names of levels, worlds and layers must be letters, digits and `_`, starting with a letter or `_`, and not a name Windows keeps for a device, such as `CON`, `NUL` or `COM1`. Every other name (entities, fields, enums and their values, tilesets, IntGrid values, tags) is letters, digits and `_` too.
- Text written in LDtk (the project's description, notes, a field's text and the words around it, rule group names) can't hold `<` or `>`, which LDtk would show as part of its own window. `&` is fine. If Studio refuses one, ask the person to take them out in LDtk and save again.
- An IntGrid layer can have at most 1,024 values, and a field's text pattern at most 256 characters.
