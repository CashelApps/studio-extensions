# People

Pick a crowd and you see it at its busiest hour. Then change it:

- **How full** shows the crowd that full above. **Fill it this much** keeps
  it. **Exact number** takes any number up to 20,000.
- **Who is in it** lists the kinds of person it is made of. Press a name
  under **Add from your game** to add one, the plus to have more of them,
  and the bin to take them out. Any object with its Template setting on can
  be in a crowd.
- **Make stand-ins** builds six people out of plain shapes, in clothes that
  suit an everyday, festival, medieval or future game. In a 2D game it draws
  them as tall as your player, with frames for walking each way, standing
  and cheering: as smooth cartoons, or in pixel art whose dots match the
  game's own.
- **How they behave** holds the crowd's own settings: how fast they walk,
  how often they go in pairs, how many stand still, what they do about
  noise and whether they make way.

Each person keeps their own look, size and colour for good, so a crowd
isn't a row of copies. A character with bones uses its own animations for
standing, walking and running. One without bones steps along with a small
bob.

In a 2D game a person uses the animations of their own sprite sheet. Name
them `walk_down`, `walk_up` and `walk_side`, or only `walk`, and the same
for `idle`, `run` and `cheer`. A sheet drawn facing right is turned round for
people going left.

## Real up close

People in a crowd are drawn, not simulated, which is why there can be
thousands. **Bring them to life** turns the few nearest a player into real
characters, with the place, the size and the clothes they had. They can be
bumped into, talked to or hurt. Choose a character of your own under **They
become** to give them things to say or sell.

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
          20.0,
          0.0,
          20.0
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
  "tool": "change_crowd",
  "arguments": {
    "add_look": "bob"
  },
  "expect": {
    "says": "2 kinds of person",
    "changes": true
  }
}
```
