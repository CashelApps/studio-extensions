# Layers and ore

What lies under the ground, from the top down. Holes, tunnels, caves and
cliffs show it wherever they cut through. The view shows your own land cut
open in front of the player, with each layer and ore named and how far down
it starts. Turn it, zoom in, or walk up to the wall.

Press **Read the game** to change what lies there. The view follows your
lists as you change them, on a copy of the game. Your game itself changes
when you press **Put it in the land**.

A flat game's view shows its mine with everything in it dug open.

## Layers

Each layer is a ground and how thick it is. The last one goes all the way
down. A layer can also end at a height instead, so a hill cuts through it.
**Layers wander** makes them rise and fall, as real ones do.

In words, that is `Grass 0.4, Ground 2.5, Sandstone 8, Rock, wavy 0.8`. Give
different ground a different stack with `;`, such as
`Sand 3, Sandstone 6, Rock; all 0.4, Ground 3, Rock`: under sand lies
sandstone, and under anything else lies earth.

## Ore

An ore is made of a ground too, one you don't use for a layer, so it has its
own look, price and hardness. Each one has:

- **Runs through**: the layers it lies in.
- **Shape**: pockets (round lumps), seams (wide flat beds, as coal lies) or
  threads (long thin lines to follow, as gold runs).
- **Share**: how much of the ground is ore, at its top and at its bottom. Give
  the bottom more and going deeper pays. From 1 to 5 in a hundred feels like
  a find.
- **Size**, and the depths it **starts** and **ends** at.

In words, `Brick: in Rock, shape pockets, share 0.02/0.045, size 2.5, from 7, to 70`.

The same ore lies in the same place each time the game is played, for every
player.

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
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          1.0,
          0.0
        ]
      }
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
          120.0,
          1.0,
          120.0
        ]
      }
    }
  ],
  "tool": "set_ground",
  "arguments": {
    "layers": "Grass 0.4, Ground 2.5, Rock",
    "veins": "Basalt: in Rock, shape seams, share 0.05, size 3, from 3, to 45"
  },
  "expect": {
    "says": "Rock all the way down",
    "changes": true,
    "game_has": "dig_layers"
  }
}
```

Read it back in words:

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
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          1.0,
          0.0
        ]
      }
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
          120.0,
          1.0,
          120.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "land",
        "key": "dig_layers"
      },
      "value": {
        "text": "Grass 0.4, Ground 2.5, Rock"
      }
    }
  ],
  "tool": "read_ground",
  "arguments": {},
  "expect": {
    "says": "Rock all the way down",
    "changes": false
  }
}
```

The view fills itself with `cut_open`, always on a copy of your game. This is
what it is asked, and run on the game itself it stops and changes nothing:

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
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "position"
      },
      "value": {
        "vector3": [
          0.0,
          1.0,
          0.0
        ]
      }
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
          120.0,
          1.0,
          120.0
        ]
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "land",
        "key": "dig_layers"
      },
      "value": {
        "text": "Grass 0.4, Ground 2.5, Rock"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "land",
        "key": "dig_veins"
      },
      "value": {
        "text": "Basalt: in Rock, shape seams, share 0.05, size 3, from 3, to 45"
      }
    }
  ],
  "tool": "cut_open",
  "arguments": {
    "shows": "ground"
  },
  "handed": {
    "trying": true
  },
  "expect": {
    "says": "Rock all the way down",
    "changes": false
  }
}
```
