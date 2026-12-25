# Paint

Pick a street or an open place. The view looks down on it, with its edge
drawn on the ground. Then paint there:

- **Busier** gathers people where you paint, such as round a fountain.
- **Quieter** thins them out, such as beside a wall.
- **Wipe** takes paint off.

The number of people stays the same: they move to where you paint. Change
the brush's size and strength in the stage's own bar, and press **Make it**
to keep the result. **Clear all the paint** goes back to a crowd that is as
busy everywhere.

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
  "tool": "paint_crowd",
  "arguments": {
    "strokes": [
      {
        "does": "more",
        "points": [
          [
            -5,
            0
          ],
          [
            5,
            0
          ]
        ],
        "reach": 6
      }
    ]
  },
  "expect": {
    "changes": true,
    "game_has": "crowd_paint"
  }
}
```
