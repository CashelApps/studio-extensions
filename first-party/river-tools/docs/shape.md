# Shape the bed

The river as if cut across, with handles to drag, over the ground along
its path. Drag the handle on the water's edge to widen it, the one on its
bed to deepen it and the one on its bank to make the bank steeper, or type
the numbers below. The dashed line is the river at its mouth.

**Along the river** draws the ground from the spring to the mouth of the
river you carved last, with a number at each place the water would run
uphill or fall. Move the pointer over it to read the height there. Press
**Read the ground again** after you change the land.

**Carve this river** carves it with this shape, along that same path, or
down from the highest ground when there is no river yet. It is one change,
and one Undo takes it back. To change a river you have carved, undo it
first: carving again digs a deeper bed in the same place.

The page is the plugin's own, so it shows in Cashel Studio on your
computer. In the web Studio, set the same numbers on
[Draw a river](draw.md).

The ground's height along a river comes from the check, asked for its
`profile`:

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
  "tool": "check_river",
  "arguments": {
    "path": [
      [
        -80,
        0
      ],
      [
        80,
        0
      ]
    ],
    "profile": true
  },
  "expect": {
    "says": "runs downhill all the way",
    "changes": false
  }
}
```
