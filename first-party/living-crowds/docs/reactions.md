# Reactions

A reaction is a rule with no script: *they* do something *when* something
happens.

- **They** cheer, do the wave, clap, run away, gather round, turn and look,
  duck or calm down.
- **When** something happens in the game, somebody comes near, every so
  often, or at an hour of the day.

The view at the top shows a crowd doing it over and over, with a ring as far
as it reaches, so you can see it before you add it.

Something that happens is an event your scripts raise with
`game.emit("goal")`. Many games and plugins raise `goal`, `won`, `lap`,
`explosion` and the others in the list already.

Leave the numbers empty for what suits the reaction. **Reaches** limits it
to people near where it happened, **Spreads at** rolls it outwards, as a
wave rolls round a stand, and **Then rests** stops it going off again at
once.

Each reaction is an object inside the crowd, or inside what it is measured
from, so you can move, copy or change it in the scene.

## Places to stop

Choose a stall, a busker or a shop window in the scene and press **Make
people stop here**. A share of those who pass walk over, stay a little while
and carry on. In a square they stand about it.

## From a script

A script can do all of this and more:

```lua
game.crowd_tell("cheer")                      -- every crowd
game.crowd_tell("flee", nil, x, y, z, 40)     -- those within 40 metres
game.crowd_fill(0.5)                          -- half as full
local near = game.crowd_count(nil, x, y, z, 10)
```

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
  "tool": "add_reaction",
  "arguments": {
    "reaction": "cheer",
    "event": "goal"
  },
  "expect": {
    "says": "cheers when",
    "changes": true
  }
}
```
