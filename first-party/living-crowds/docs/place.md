# Place a crowd

Pick a kind of place, then drag over the ground:

| Kind | Draw |
|---|---|
| Streets | Round the part of town to fill. Every pavement fills if you draw nothing. |
| Market, square, park, station, concert, rally | Round the place, or straight across it. |
| Stadium stand | Along the front row, from one end to the other. |
| Queue, stroll, parade, race | Along the way they go. End where you began and they go round and round. |

The view looks down on the ground where the player starts, so there is room
to draw. Hold the right button to look round and walk with W, A, S and D,
or drag with the middle one to slide the ground along.

You see the real crowd before you keep it, and each new line replaces the
last try. **Make it** keeps exactly what you saw, as one change.

**How full** works out how many people fit. Choose **Exact** to give a
number. **Hours** says when they are about, and **They watch** turns them
towards a stage, a pitch or a statue.

Streets need a road with pavements. Everything else works on any ground,
hills and floors too, and people walk round walls and furniture.

## In a 2D game

Draw on the game's own picture, in the same way. People are drawn as sprites
as tall as your player, and they walk in front of and behind things as they
would. The view starts on your player: drag with the middle or right button
to slide the picture along, and use the wheel to see more of it or less.

- **Seen from above**, as a village or a dungeon is, every kind of place
  works. Streets follow roads drawn with the Studio's road tool. A stand's
  rows go up the picture.
- **Seen from the side**, as a platform game is, people walk along whatever
  ground is under the place you drew, up and down its steps. Some pass
  behind your player and some in front. Streets don't work here, because no
  road is drawn from the side: use a square, a stroll or a parade.

[Town life](life.md) and [Traffic](traffic.md) are for 3D games.

## On an object

You can also press an object's menu on the Objects tab and choose **Fill
this with people**. A floor is filled from edge to edge.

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
    },
    {
      "edit": "create_object",
      "object": "ann",
      "name": "Ann",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "template"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "shape"
      },
      "value": {
        "text": "capsule"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "scale"
      },
      "value": {
        "vector3": [
          0.5,
          0.9,
          0.5
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "ann",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          -20.0,
          0.0
        ]
      }
    },
    {
      "edit": "create_object",
      "object": "bob",
      "name": "Bob",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "bob",
        "key": "template"
      },
      "value": {
        "bool": true
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "bob",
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
        "object": "bob",
        "key": "scale"
      },
      "value": {
        "vector3": [
          0.4,
          1.6,
          0.4
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "bob",
        "key": "position"
      },
      "value": {
        "vector3": [
          2.0,
          -20.0,
          0.0
        ]
      }
    }
  ],
  "tool": "add_crowd",
  "arguments": {
    "kind": "square",
    "at": [
      0,
      0
    ],
    "size": [
      20,
      0,
      20
    ],
    "how_many": 60
  },
  "expect": {
    "says": "60 people",
    "changes": true
  }
}
```
