# Grounds and prices

What each ground is to dig:

- **Gives**: the item that goes in the bag. Two grounds can give the same one.
- **Sells for**: what the shop pays for one. 0 is worth nothing.
- **Hardness**: seconds one bite takes with a tool of power 1. A tool of
  power 2 takes half as long. Soft earth is about 0.5 and hard rock 2 to 5.
- **Tool tier**: the lowest tool that digs it at all. 0 is any tool. Use it to
  keep the best ore for players who have bought a better one.
- **Ore**: the detector finds it.
- **Never**: nothing digs it, such as a road or the floor of a base.

**Everything else** covers each ground the list leaves out.

**Names, colours and amounts** sets what players read, the colour of the
item's mark, and how many come out of a cubic metre.

In words, one ground is
`Brick: hard 3, tier 1, gives Iron 4, worth 8, called Iron ore, ore, colour #b5653a`.

The digging screen shows new names and prices as soon as you put them in the
game. Open [Balance](balance.md) next to see how it plays out.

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
    "ground": "Basalt: hard 2, gives Coal 4, worth 3, called Coal, ore; all: hard 1",
    "tools": "Spade: power 1, bite 0.9, reach 3.5; Pick: power 2, bite 1, reach 3.5, tier 1, price 60",
    "bags": "Pouch: room 40; Satchel: room 100, price 50"
  },
  "expect": {
    "says": "Players dig with Spade and Pick",
    "changes": true,
    "game_has": "Spade"
  }
}
```
