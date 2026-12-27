---
name: tiled-bridge
description: Help a person make and change a 2D level in Tiled, the map editor, and bring each save back to the same Studio level as tile maps, collision, objects and start points.
---

# Bridge for Tiled

Use this desktop plugin when the person asks for Tiled, or wants to change a level that came into Studio as a Tiled map (`.tmx` or `.tmj`). It requires their own Tiled 1.10 or newer and permission in Customize. Check that the plugin is on for this game. If Studio cannot find Tiled, explain how to choose the installed program in Customize. Never bypass a permission request or install software.

## Choose the work

Use one level per call. When an asset button supplies the level, omit the `asset` argument. Find the level's asset id in the game's assets. If several levels match, ask which one the person means.

- To let the person draw, choose **Edit in Tiled** on the level or call `edit_in_tiled` with `{"asset":"level"}`. It opens a window. Only open it when the person wants to work in the editor.
- To change the level yourself, call `change_level_in_tiled` with the `changes` in order. Positions are cells from the map's top-left at 0, 0. Read the level's layer names, tilesets and objects from the Studio level first, and use the names Tiled shows. Example: `{"asset":"level","changes":[{"do":"fill","layer":"Ground","x":0,"y":9,"width":20,"height":1,"tile":3}]}`.
- `resize` to a smaller map drops the tiles and objects outside it. Say so and get a yes before you do it.
- Don't call `change_level_in_tiled` while the person has the level open in Tiled: their next save would be refused.
- To make a start point, add an object whose name or class is `Start`, `Spawn`, `Player`, `PlayerStart`, `PlayerSpawn`, `SpawnPoint` or `StartPoint` (capitals, spaces and `_` don't matter), or give it a true bool property with one of those names. A checkpoint or respawn point is not a start point: give it another name, such as `Checkpoint`, and it comes in as a marker with its properties.
- To make a solid shape, draw a rectangle or an ellipse and give it the class `Solid`, `Collision`, `Collider`, `Wall` or `Blocked`, or put it on a layer with one of those names. A tile is solid when its tileset gives it collision shapes, or a true `collides` or `solid` property, in Tiled.
- Objects you add inside the level in Studio stay when Tiled saves.

## Check the result

- Ask the person to close Tiled before Studio: a save made after Studio has closed doesn't reach the game.
- Confirm Studio accepted the update before reporting success. Report what the tool said. Undo in Studio reverses the whole change.
- Tiled's map is the source. Change the level's tiles and objects through Tiled, not by editing its tile maps in Studio, or the next save from Tiled sets them back.
- A save from an older window is refused when the level changed in Studio. Ask the person to use **Save As** in a folder of their own to keep their version, since some versions of Studio remove a save they refused, then close the map and open the level again from Studio.
- Keep tilesets and pictures inside the level's folder. Studio brings back at most 128 files and 64 MB.
- Tileset pictures must be PNG or JPEG files of their own, not saved inside the map or tileset. Studio refuses any other kind.
- Studio refuses a map or tileset holding anything a current Tiled doesn't write, and says where. Ask the person to open the file in a current Tiled, detach any templates, save it again and bring it again.
- A tileset can describe at most 65,536 tiles one by one, and a shape can have at most 1,024 points.
- Names, classes and property names in a map or tileset can't hold `<` or `>`; a property's value and a text object's words can. If Studio refuses one, ask the person to rename it in Tiled and save again.
