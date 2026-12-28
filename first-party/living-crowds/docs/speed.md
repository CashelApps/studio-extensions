# Speed

A crowd costs by how many people are in view, not by how many it has.

- **People drawn at once** is the most the game ever draws. Past it some may
  not show, so keep it above what your widest view needs. A stand or square
  that holds more than it shows raises it, and says so.
- **How far they are seen** hides people beyond that many metres. A 2D game
  has no need of it: it draws whoever is in its picture.

A game with a flat (orthographic) camera, one that shows another camera's
view on a screen in its world, or one in an older browser shows about 800
people at once at the most, whatever you choose here, and about 250 in a
browser. Fill such a game with smaller crowds.

The same goes for people you give a material that is toon, flat-shaded,
glowing or see-through. For a full stadium, use plain lit materials, as the
stand-ins have.

If a game runs slowly, use fewer kinds of person first: six kinds cost less
than thirty, and colours and sizes vary at no cost. Then lower how many
real characters come to life up close.

Games people play together online are fine too. **Real up close** and
**Traffic** look after a few people and cars at a time, so eight players with
64 real people and 200 cars round them stay well inside what an online
game's scripts may do.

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
      "object": "world",
      "name": "World",
      "parent": {
        "scene": "main"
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
        "key": "scale"
      },
      "value": {
        "vector3": [
          400.0,
          1.0,
          400.0
        ]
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
        "vector3": [
          0.0,
          -0.5,
          0.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ground",
        "key": "body"
      },
      "value": {
        "text": "static"
      }
    }
  ],
  "tool": "set_limits",
  "arguments": {
    "most_drawn": 3000,
    "seen_from": 200
  },
  "expect": {
    "says": "At most 3,000",
    "changes": true,
    "game_has": "crowd_figures"
  }
}
```
