# Player and shop

## Who digs

**Make it dig** gives the player digging on buttons nothing else in the game
uses, on a keyboard and a controller. By default that is the left mouse button
or right trigger to dig, Q or the right bumper for the next tool, and G or the
left bumper to listen for ore.

Anything else can dig too. A drill truck digs where it is steered while
somebody sits in it. A mole or a mining machine digs by itself. Give it a tool
of its own if the game's are too weak, and `none` to go back to the game's.

On all of this page, a box left empty keeps what the game has. Pick somebody who
digs already, change one thing, and the rest stays.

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
  "tool": "make_digger",
  "arguments": {},
  "expect": {
    "says": "Hero digs where the camera looks",
    "changes": true,
    "game_has": "diggable_worlds.digger"
  }
}
```

## Shop

Adds a stall near the player, or makes something you have into the shop: a
person, a truck, a machine. It buys what players carry and sells the next tool
and bag. If the game keeps money already, name it, such as `wallet.coins`, and
the shop pays into it.

Shops pay in whole coins. What is too little for one stays in the bag until there
is more of it.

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
  "tool": "make_shop",
  "arguments": {},
  "expect": {
    "says": "buys what players",
    "changes": true,
    "game_has": "diggable_worlds.depot"
  }
}
```

## Blasting

Charges players throw, or barrels that go off when another blast reaches them.
A charge lands where the player aims when that is in reach. Further off, or
aimed at the sky, it flies that way and falls: the digger's `throw_speed` says
how fast.
A blast digs a round hole, leaves ore that is too hard for it, pushes and
hurts what is near, and puts part of what it dug in the thrower's bag. Barrels
give theirs to whoever threw the charge that set them off.
A wide hole opens outward from its middle, a piece at a time, so the game never
stops for it. How long that takes depends on how fine the land is. On land you
start digging in, a blast of 3 m takes less than half a second and one of 8 m
about four. Once hills or a painting set the land's samples further apart, both
are quicker. When a blast is slow on your land, `make_charge` and
`check_digging` say how long it takes.
Loose pieces fly out of the middle of a hole. The rest of a wide one is gone in
the bang, so it stays open and the game stays smooth.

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
  "tool": "make_charge",
  "arguments": {
    "charge_way": "barrel",
    "charges": 3
  },
  "expect": {
    "says": "blast barrel",
    "changes": true,
    "game_has": "diggable_worlds.charge"
  }
}
```

## Rocks to dig up

Rocks, crystals, wrecks or stumps that break in a few bites, give what their
ground gives, and can grow back. They work in games with no diggable land at
all. Pick something you have to make it one, or scatter new rocks near the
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
  "tool": "make_ore_rocks",
  "arguments": {
    "rock_ground": "Rock",
    "rock_count": 5,
    "rock_returns": 60
  },
  "expect": {
    "says": "Added 5",
    "changes": true,
    "game_has": "diggable_worlds.deposit"
  }
}
```
