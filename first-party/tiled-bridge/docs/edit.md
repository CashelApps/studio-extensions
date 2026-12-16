# Edit in Tiled

Select **Edit in Tiled** on a level in Assets. Tiled opens the level's map with its tilesets beside it. Draw, place objects and save with Ctrl+S or Cmd+S. Each save that Studio accepts updates the same level: its tile maps, collision, objects and start points. Undo in Studio reverses that change.

- Keep tilesets and pictures inside the level's folder. Studio brings back the map, its tilesets and their pictures, at most 128 files and 64 MB, never a link.
- A tile layer becomes a tile map, and its solid tiles become collision. Name an object or its class `Spawn` or `Start` for a start point, and `Solid` or `Collision` for a solid shape.
- **Save As** to another filename creates a separate map that Studio does not bring back. Close Tiled to end the session.
- A setting you changed on a level object in Studio stays as you left it when the same setting is unchanged in Tiled. An object you deleted in Studio stays deleted.

## Avoid overwriting newer edits

Edit one level in one window at a time. If the level changed in Studio while Tiled has it open, Studio refuses the next save and says so. Close Tiled and open the level again from Studio.

```cashel-call
{
  "tool": "edit_in_tiled",
  "arguments": { "asset": "level" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
