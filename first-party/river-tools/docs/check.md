# Check

Reads the ground along the river you drew, or the one carved last, and
says where the water would have to run uphill and where it drops steeply
enough to fall. The banner gives its length and the heights at its spring
and mouth; the table lists each place, spring first. The count beside
Check in the sidebar is how many there are. It changes nothing.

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
