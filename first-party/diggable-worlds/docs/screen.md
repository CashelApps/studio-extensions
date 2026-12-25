# On screen

Puts digging on the game's screen in one of six looks: plain, sci-fi, pixel,
industrial, cartoon or storybook. The rest of your screen stays as it is.
Each card is a picture of that look in a game.

**Show only** picks which parts show: money, the bag, the tools, depth, the
bite's progress, the ore detector and the shop. The line above it says what
shows now, and picking nothing leaves that as it is. They scale to the player's
screen and leave the middle clear. On a phone held upright the bag
moves up under the money, so the tools have the whole width.

Words show in your game's own font. A game with no font shows no words on any
screen, so give it one first: Inter suits the plain look, Orbitron sci-fi,
Pixelify Sans pixel, Barlow Condensed industrial, Fredoka cartoon and Lora
storybook. All six are free, and Screens in the Studio adds them.

The kit keeps its part of the screen between two marks,
`<!-- diggable-worlds:hud -->` and `<!-- /diggable-worlds:hud -->`. Putting
it on screen again writes that part anew, so keep your own changes outside the
marks. To restyle it, set its `--dw-` variables in your screen's own style, such
as `.dw-ui.dw-ui { --dw-accent: #ff8a3d; --dw-font: Fredoka; }`.

To draw a screen of your own instead, read these numbers of the player's:

| In your screen | What it is |
| --- | --- |
| `me.dig_bag.money` | Money, unless the shop pays into your game's own |
| `me.dig_bag.used`, `me.dig_bag.room` | What the bag holds and how much fits |
| `me.dig_bag.c1` to `me.dig_bag.c12` | How much of each thing, in the order the ground first gives them |
| `me.digger.tool`, `me.digger.owned` | The tool in hand and the best one bought, from 1 |
| `me.digger.progress` | How far the bite has got, from 0 to 1 |
| `me.digger.depth` | How many metres down the ground pointed at lies |
| `me.digger.aim` | 0 nothing, 1 can dig, 2 needs a better tool, 3 never digs, 4 bag full, 5 out of reach |
| `me.digger.ping_far` | How far the ore is that the detector hears |
| `me.digger.charges` | Charges left |
| `me.digger.shop` | On while a shop is near |

**Save the game every** also saves each player's game as they play, with their
holes, bag and money.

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
  "tool": "add_dig_hud",
  "arguments": {
    "hud_look": "storybook"
  },
  "expect": {
    "says": "The storybook look shows",
    "changes": true,
    "game_has": "diggable-worlds:hud"
  }
}
```
