# Land and caves

## The land on top

Shapes the ground: flat, rolling hills, mountains, or a flat-topped hill. The
layers and ore follow the new shape. Do this before you put houses and trees
on it. A game with no land gets a piece to dig, as deep as you say. **Flat**
levels the hills you have, so leave the page alone to keep them.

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
  "tool": "shape_land",
  "arguments": {
    "shape": "hills",
    "shape_height": 8,
    "shape_size": 40
  },
  "expect": {
    "says": "hills, up to 8 m high",
    "changes": true
  }
}
```

## Caves

Carves caves under the land, or under and around something you pick:

- **Rooms and tunnels**: rooms joined by winding tunnels.
- **Broken ground**: cracks and hollows close together.
- **Worn by water**: long halls, as water leaves them.

**Ways in** is how many openings reach the surface. Players can also dig
their own way into a cave with none. Another **Pattern** gives other caves,
and one Undo fills them in.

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
  "tool": "carve_caves",
  "arguments": {
    "caves_across": 60,
    "caves_deep": 20,
    "caves_seed": 3
  },
  "expect": {
    "says": "Carved",
    "changes": true
  }
}
```

## Look inside

The view shows your land cut open, with the caves and dug holes really in it.
Move the cut with **Where on the land**, turn it with **Cut it**, and set how
wide and how deep it goes. **Show it** tries the shape and the caves you have
set beside it on a copy of the game, so you see them before you press
**Shape the land** or **Carve caves**.

`see_inside` tells the assistant the same in words: how much is each ground
and how much is hollow.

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
  "tool": "see_inside",
  "arguments": {
    "cut_wide": 60
  },
  "expect": {
    "says": "Cut Land open",
    "changes": false
  }
}
```

## A mine for a flat game

A flat (2D) game digs a mine made of blocks, seen from the side. It has the
same layers, ore, tools and prices as land. Its block is one object, called
Mine cell: give that a picture and every block wears it, in its ground's
colour. A new mine reaches down to its lowest ore, and a box you leave empty
keeps what the mine has.

A game drawn in pixels, where a block is 16 or 32 across, says how long a metre
is with the `metre` setting of its digging rules. Reaches, blasts and shops
measure by it. **Set up digging** works it out from the game's tiles or its
player.

```cashel-call
{
  "space": "2d",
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
        "vector": [
          0.0,
          1.0
        ]
      }
    }
  ],
  "tool": "make_flat_mine",
  "arguments": {
    "mine_wide": 20,
    "mine_deep": 30
  },
  "expect": {
    "says": "20 blocks wide",
    "changes": true,
    "game_has": "flat_mine"
  }
}
```

## A world made of blocks

When the World is made of blocks, players dig the blocks the game's own
scripts lay. No land is added, and there are no layers to write: each block's
number is one kind of ground, which says how hard it is, what it gives and
what digs it.

**Set up digging** reads the blocks' size and colours and works out which
ground each one is. Only a block whose colour the game chose, and close to an
ore's own, becomes ore. The popup's **Layers and ore** page then lists
your blocks: pick another ground for any that's
wrong. The assistant does the same with `set_rules`, by a ground's name or by
what players call it:

```text
blocks: "1 Grass, 2 Ground, 3 Rock, 4 Gold ore"
```

Ore and caves come from the script that fills the world: lay a block of gold
where you want gold. `check_digging` says which ores no block is yet. A bite
takes whole blocks, up to four across, and a blast takes a ball of them. Someone
who puts ground back lays the block it came from.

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
      "value": true
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "world",
        "key": "block_world"
      },
      "value": true
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "world",
        "key": "block_size"
      },
      "value": {
        "number": 0.5
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "world",
        "key": "block_palette"
      },
      "value": {
        "text": "659448 665c3b 666c6f f2b632"
      }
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
    }
  ],
  "tool": "set_up",
  "arguments": {
    "world": "Gold rush hills"
  },
  "expect": {
    "says": "block 4 is Gold ore",
    "changes": true,
    "game_has": "dig_site"
  }
}
```
