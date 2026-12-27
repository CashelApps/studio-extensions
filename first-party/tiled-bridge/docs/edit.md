# Edit in Tiled

Select **Edit in Tiled** on a level in Assets. Tiled opens the level's map with its tilesets beside it. Draw, place objects and save with Ctrl+S or Cmd+S. Each save that Studio accepts updates the same level: its tile maps, collision, objects and start points. Undo in Studio reverses that change.

- Keep tilesets and pictures inside the level's folder. Studio brings back the map, its tilesets and their pictures, at most 128 files and 64 MB, never a link.
- Save tileset pictures as PNG or JPEG files of their own, not inside the map or tileset. Studio refuses any other kind.
- Studio reads maps and tilesets as a current Tiled saves them. It refuses a file that holds anything else, such as a form only an older Tiled writes, an object made from a template or a tileset file that points to another tileset, and says where in the file it is. Open the file in a current Tiled, detach any templates, save it again and bring it again.
- A tileset can describe at most 65,536 tiles one by one, and a shape can have at most 1,024 points.
- Names, classes and property names in a map or tileset can't hold `<` or `>`, as Tiled can show them as rich text that loads pictures. A property's value and a text object's words can. `&` is fine everywhere.
- A tile layer becomes a tile map, and its solid tiles become collision. A tile is solid when its tileset gives it collision shapes, or a true `collides` or `solid` property.
- An object whose name or class is `Start`, `Spawn`, `Player`, `PlayerStart`, `PlayerSpawn`, `SpawnPoint` or `StartPoint` (capitals, spaces and `_` don't matter) becomes a start point, as does one with a true bool property of one of those names. A checkpoint or respawn point is not a start point: name it something else, such as `Checkpoint`, and it comes in as a marker with its properties.
- An object with the class `Solid`, `Collision`, `Collider`, `Wall` or `Blocked`, or on a layer with one of those names, becomes a solid shape when it is a rectangle or an ellipse.
- **Save As** creates a separate map that Studio does not bring back. Pick a folder of your own for it: Tiled offers the folder Studio opened the map in, which is only for this edit.
- If Tiled is already open, the level opens in a new tab there. Studio watches it until that Tiled or Studio closes.
- Close Tiled to end the session, and close it before Studio. A save made after Studio has closed doesn't reach the game, and Studio may remove it later. If Studio refused your last save, use **Save As** in a folder of your own first, so you have your work in a place you chose.
- A setting you changed on a level object in Studio stays as you left it when the same setting is unchanged in Tiled. An object you deleted in Studio stays deleted, and objects you added inside the level in Studio stay.

## Avoid overwriting newer edits

Edit one level in one place at a time, and don't ask the assistant to change it in Tiled while you have it open. If the level changed in Studio while Tiled has it open, Studio refuses the next save and says so. Use **Save As** in a folder of your own to keep your version, then close the map and open the level again from Studio.

```cashel-call
{
  "tool": "edit_in_tiled",
  "arguments": { "asset": "level" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
