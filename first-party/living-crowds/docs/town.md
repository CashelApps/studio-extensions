# Town map

The town as it is in your game, seen from above and playing. Each crowd is
outlined on the ground with its name and how many people are about: streets
are blue, open places green, routes purple and stands yellow. A red ring is
somewhere people stop. Where crowds stand close together, a name moves along
its own crowd until you can read it.

Slide **At this hour** to see the town fill and empty. Press a crowd's name
to go to it, then change its people, its day or its paint with the buttons
below. **Whole town** goes back to all of it.

It is the Studio's own live view, so you can drag to turn it, scroll to come
closer and press Stop to hold it still. Nothing you do there changes the
game.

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
  "tool": "show_crowds",
  "arguments": {
    "shows": "town"
  },
  "expect": {
    "says": "50 of 50 people are about",
    "changes": false
  }
}
```
