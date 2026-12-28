# Draw a river

This page is for a 3D terrain. In a 2D or tile game, use
[Draw in tiles](tiles.md).

The stage on the left shows the land as it is beside the land with the
river. Pick the terrain, then drag a line from where the river rises to
where it ends; each stroke draws it again. The settings on the right set
its shape (its width at the spring and at the mouth, its depth, how steep
its banks are, and whether it winds through low ground) and its water and
shore (how fast it flows, what its shore is made of and how wide, and
foam). Arrows along the river show which way its water runs, white where
it rushes. They are drawn on the stage and never put in the game. Press
Make it on the stage to keep the river.

The **River brush** on the game window's tool strip (Shift+R) draws the
same river straight onto the land in the game window: drag from the
spring to the mouth and the river's line, its banks and the way it runs
show as you drag; let go and it is carved, with the settings on the
River page. One Undo takes it back.

**Carve from the hills** finds a way down on its own, with no line to draw.
The example below instead draws a route through three specific points.
If the bed cannot be carved, the previous river's path, flow and foam stay
as they were. To move a successful carve, undo it first.

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "land",
      "name": "Land",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "land",
        "key": "shape"
      },
      "value": {
        "text": "plane"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "land",
        "key": "scale"
      },
      "value": {
        "vector3": [
          200.0,
          1.0,
          200.0
        ]
      }
    }
  ],
  "tool": "carve_river",
  "arguments": {
    "path": [
      [
        -80,
        -20
      ],
      [
        0,
        10
      ],
      [
        80,
        30
      ]
    ],
    "width": 6
  },
  "socket": "tab.objects.item",
  "handed": {
    "object": "land"
  },
  "expect": {
    "says": "Carved a river",
    "changes": true
  }
}
```
