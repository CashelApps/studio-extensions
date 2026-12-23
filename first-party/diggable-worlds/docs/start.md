# Start

Shows how far the game's digging has got. Each step says what it is for, and
the button at the top goes to the next one.

**Set up digging** does every step at once from the world you pick. It keeps
what the game already has: your land keeps its shape, your player stays, and
the rest of your screen is left alone. A game with no land gets a flat piece,
200 m across, and a plain flat floor makes way for it. In a flat game the
mine goes beside or under the player, in room cut out of the tiles. Where the
game takes a life for falling, or its camera stops at the floor, that moves
down to the bottom of the ground. One Undo takes it all back.

- **The ground on top**: the world can cover your land in its own ground, or
  leave it as you painted it. Left alone, land that is all one ground is
  covered, and painted land is kept.
- **Blasting charges**: players also carry charges to throw, and the shop
  sells more.
- **A shop**: a stall near the player that buys what they dig. Switch it off
  for a game that isn't about money.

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
    }
  ],
  "tool": "set_up",
  "arguments": {
    "world": "Gold rush hills",
    "with_charges": true
  },
  "expect": {
    "says": "Set up Gold rush hills",
    "changes": true,
    "game_has": "dig_layers"
  }
}
```
