# Tools and bags

Players start with the first tool and the first bag, and buy the next one at
a shop.

A tool has:

- **Power**: how many times faster it digs than power 1.
- **Bite**: how far one bite reaches each way, in metres. Bigger bites dig
  wider tunnels. A player fits through a bite of about 0.9.
- **Reach**: how far away it digs.
- **Tool tier**: the hardest ground it digs.
- **Shape**: round, block or drill. A block bite leaves square rooms.
- **Price**: what the shop asks. The first one is free.

A bag has **room** for so many things and a **price**.

A good rule is to make each tool about twice as fast as the last, and let it
reach one ore the last one couldn't. Then every upgrade opens something new.
There is room for eight tools and eight bags.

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
  "tool": "set_rules",
  "arguments": {
    "tools": "Shovel: power 1, bite 0.9, reach 3.5; Drill: power 4, bite 1.2, reach 4, tier 2, price 600, shape cylinder"
  },
  "expect": {
    "says": "Shovel and Drill",
    "changes": true,
    "game_has": "Drill"
  }
}
```
