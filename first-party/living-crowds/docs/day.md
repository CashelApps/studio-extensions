# Its day

A crowd can fill and empty through the game's day. Pick a ready-made day,
such as shop hours or rush hours, and move when it opens and closes. Or draw
the curve yourself, with midnight at both ends.

The view at the top shows the crowd at any hour, on the day it has, the one
you picked or the one you drew. Switch on **Let the day go by** to watch all
of it pass in two minutes. Your game keeps its own day until you press
**Use this day** or **Use this curve**.

The hours follow the game's own clock, the one its sun follows. If the day
passes in your game the town wakes, fills and goes home. If the clock stands
still, the crowd is as full as it is at that hour.

**Use it for every crowd** gives the whole town the same day.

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
      "object": "fans",
      "name": "Fans",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "fans",
        "key": "crowd"
      },
      "value": {
        "text": "area"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "fans",
        "key": "crowd_people"
      },
      "value": {
        "int": 50
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "fans",
        "key": "crowd_looks"
      },
      "value": {
        "text": "ann"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "fans",
        "key": "crowd_size"
      },
      "value": {
        "vector3": [
          40.0,
          0.0,
          40.0
        ]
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
    }
  ],
  "tool": "change_crowd",
  "arguments": {
    "keeps": "shops",
    "opens": 9,
    "closes": 17
  },
  "expect": {
    "changes": true,
    "game_has": "crowd_hours"
  }
}
```
