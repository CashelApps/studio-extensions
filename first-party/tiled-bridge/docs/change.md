# Change a level in Tiled

The assistant uses `change_level_in_tiled` to change a Tiled level in Tiled itself. Tiled runs hidden, makes the changes in order and saves the map once, in its own format. The same Studio level updates as one change, and Undo in Studio reverses it. Open the level with **Edit in Tiled** afterwards to carry on by hand. Close it in Tiled before you ask for a change, or Studio refuses your next save there.

Positions and sizes are in cells, counted from the map's top-left cell at 0, 0. A tile is its number in its tileset, -1 for an empty cell, from the map's first tileset unless `tileset` names another.

| `do` | What it changes |
| --- | --- |
| `set_tiles` | Sets `rows` of tiles on a tile `layer`, from cell `x`, `y`. |
| `fill` | Fills `width` by `height` cells from `x`, `y` with one `tile`, or empties them with -1. |
| `add_object` | Adds an object `name` to an object `layer` at `x`, `y`: a point, or a rectangle with `width` and `height`, with an optional `class` and `properties`. |
| `move_object` | Moves the object `name` on `layer` to `x`, `y`. |
| `remove_object` | Removes the object `name` from `layer`. |
| `set_property` | Sets `properties` on the map, on `layer`, or on the object `name` on `layer`. |
| `add_layer` | Adds a `tiles` or `objects` layer named `layer` on top. |
| `resize` | Resizes the map to `width` by `height` cells, shifting what is there by `x`, `y`. Tiles and objects outside the new size are removed. |

One call makes at most 256 changes and sets at most 65,536 cells in each change. A name that matches no layer or object, or more than one, stops the job before anything is saved.

```cashel-call
{
  "tool": "change_level_in_tiled",
  "arguments": {
    "asset": "level",
    "changes": [
      { "do": "fill", "layer": "Ground", "x": 0, "y": 9, "width": 20, "height": 1, "tile": 3 },
      { "do": "add_object", "layer": "Objects", "name": "Start", "class": "Spawn", "x": 2, "y": 8 }
    ]
  },
  "socket": "assistant.commands",
  "expect": { "says": "filled" }
}
```
