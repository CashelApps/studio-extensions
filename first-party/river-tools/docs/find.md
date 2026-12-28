# Find rivers

Shows where the land's own rivers would run, before anything is carved.
River Tools reads the ground, works out where the rain on it would
gather, and finds up to three rivers, the biggest first. The stage shows
the whole scene as it is, with an arrow along each river pointing the way
its water would run, white where it would rush.

Under the stage, **Carve river 1**, **2** and **3** each carve the river
of that number, with the width, depth, banks and shore set on
[Draw a river](draw.md). One Undo takes it back.

The assistant finds the same rivers with `find_rivers`, which gives each
one's path, how much of the land's rain it carries and how far it drops,
and carves one with `carve_river`'s `river`. Flat ground has no rivers of
its own, as the example below shows: shape some hills first, or draw a
river across it.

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
  "tool": "find_rivers",
  "arguments": {},
  "expect": {
    "says": "too flat for rain to gather",
    "changes": false
  }
}
```
