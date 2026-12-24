# Check

Reads the ground along the river you drew, or the one carved last, and
says where the water would have to run uphill and where it drops steeply
enough to fall. The banner gives its length and the heights at its spring
and mouth; the table lists each place, spring first. The count beside
Check in the sidebar is how many there are. It changes nothing.

River Tools also checks by itself after each change the assistant makes
to the game. If the change left the river carved last climbing by more
than its water is deep, the assistant is told where, and what would put it
right: ground raised in its bed, or a road laid across it on a bank too
low for a culvert. The water is four fifths as deep as the bed is cut. On
a river over 1,200 m long it looks only at 64 places along the way, so
something narrow between them can be missed. A river taken back with Undo
is no longer checked, and your own changes never start a check.

In a 2D or tile game the same check says where the river is dry, blocked,
hidden, past the map's edge or spilling. See [Draw in tiles](tiles.md).

An incomplete path gives a warning. A gap between samples can hide a hill
or a drop, so move the line inside the terrain and check again. A flat
route can pass the check. It needs a positive flow speed for a current.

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
    ]
  },
  "expect": {
    "says": "runs downhill all the way",
    "changes": false
  }
}
```
