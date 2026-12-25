# Draw in tiles

For a 2D game, a pixel-art map or any other level painted with tiles. The
river is laid in the game's own water tiles, with its own shore tiles
beside them, and its current follows every bend. What swims is carried
along it.

Pick the tile map on the stage, then drag a line from where the river
rises to where it ends. The stage shows the map as it is beside the map
with the river. Press Make it to keep it: it is one change, and one Undo
takes it back. The **River brush** (Shift+R) draws the same river straight
onto the map in the game window, with the settings on this page. When the
line runs over tile maps in more than one scene, it asks which scene.

On the map it is laid in, the river takes the place of what was painted
under it, a wall or a path as much as grass. Water already there keeps its
tiles, fords and other shallow ones too.

## Your tiles

River Tools brings no tiles of its own. Give the **water tile** by its
number in the tile set, or the character the map paints it with. When the
map already has one tile for water, or a river laid here before, leave it
empty and the river uses the same tiles.

Where a tile set has tiles for each edge and corner, choose **Joins up**
with 16 or 47 tiles and give the first of them, and the river's banks join
up by themselves, with water already on the map too. The **shore tile** is
laid beside the water, and works the same way.

## Seen from above or from the side

- **From above**, the river is as wide as you set it at its spring and at
  its mouth.
- **From the side**, the line is the water's surface. Water stays level,
  so where the line climbs the surface doesn't. The river is as deep as
  you set it. Solid ground is dug out and the water goes on a tile map of
  its own, so characters swim in it. Ground that makes its own caves as
  the game starts can't be dug: they would fill the bed in again.

**Work it out** looks at how the game's characters move. Choose Above or
The side when it guesses wrong.

A tree, a wall or a roof on another tile map stays over the river unless
**Clear what lies over it** is on. That switch is for rivers you draw; the
assistant rubs nothing out unless it is asked to. **Check nothing is in its
way** lists each place the river is dry, blocked, hidden, past the map's
edge or spilling out of its banks, and names a turned map or one with caves
of its own, which it can't look over. After a change the assistant makes,
River Tools looks by itself for a stretch of more than four tiles left dry.

## Things that float

The plugin's **Floats along** behaviour carries a leaf, a log or an empty
boat down the river, round its bends. It can turn the picture downstream,
ride the surface in a game seen from the side, and set off again from
where it began. A script reads the same current with
`game.water_at(x, y, 0)`: the water's surface, then the current across and
up, in tiles a second.

```cashel-call
{
  "space": "2d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "ground",
      "name": "Ground",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "position"
      },
      "value": {
        "vector": [
          -12.0,
          7.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "tiles"
      },
      "value": {
        "text": "111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111/111111111111111111111111"
      }
    }
  ],
  "tool": "carve_river",
  "arguments": {
    "path": [
      [
        -4,
        7
      ],
      [
        -2,
        2
      ],
      [
        3,
        -1
      ],
      [
        5,
        -7
      ]
    ],
    "width": 3,
    "water_tile": "7",
    "shore_tile": "s"
  },
  "expect": {
    "says": "Carved a river",
    "changes": true,
    "game_has": "flow_path"
  }
}
```
