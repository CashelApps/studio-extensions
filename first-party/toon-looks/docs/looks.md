# Looks

Six cards, one for each look. One press styles the whole 3D game: its
materials, its plain shapes, its world and its cameras, as one change one
Undo takes back. Pressing another look changes it in place. What the
press did shows under the cards. **Take the look off** puts the game's
materials, shapes, world and cameras back as they were, keeping anything
changed since.

If a material already uses an id that a new paint would need, Toon Looks
keeps that material and skips those shapes. To style them, give the shapes
a standard material of their own and reapply the look. An outline-only
look works on a world even when it has no materials to turn toon.

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "park",
      "name": "Park"
    },
    {
      "edit": "create_object",
      "object": "world",
      "name": "World",
      "parent": {
        "scene": "park"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "world",
        "key": "world"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "set_material",
      "material": "grass",
      "definition": {
        "name": "Grass",
        "colour": "#4c8c3cff",
        "metalness": 0.0,
        "roughness": 0.9
      }
    },
    {
      "edit": "create_object",
      "object": "ground",
      "name": "Ground",
      "parent": {
        "scene": "park"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "shape"
      },
      "value": {
        "text": "box"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "material"
      },
      "value": {
        "material": "grass"
      }
    }
  ],
  "tool": "apply_look",
  "arguments": {
    "preset": "cartoon"
  },
  "expect": {
    "says": "Gave the game the Bold cartoon look",
    "changes": true
  }
}
```

A game that wears no look has nothing to take off:

```cashel-call
{
  "space": "3d",
  "tool": "take_off_look",
  "expect": {
    "says": "nothing to take off",
    "changes": false
  }
}
```
