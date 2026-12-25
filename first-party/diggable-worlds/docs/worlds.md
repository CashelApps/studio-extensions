# Worlds

Nine worlds, each with a picture of its land cut open. Pick one and the view
beside the cards shows it under your own land, cut open, with each layer and
ore named. That view is a copy: nothing in your game changes until you use a
world. A ground your game doesn't have yet is one plain colour there, and gets
its surface once it is in your game. **Use world** puts one under your land
and brings its prices, tools and bags. Your land's shape, your player and your
shop stay.

| World | What it is like |
| --- | --- |
| Gold rush hills | Earth, sandstone and rock. Coal near the top, gold and crystal deep down. |
| The deep mine | Two hundred metres down, each layer harder and richer. |
| Free digging | Soft ground with no ore and no shop, for building, hiding and tunnels in a battle. |
| Ice caverns | Deep snow over blue ice, with frost gems in the walls. |
| Volcano island | Ash and basalt over hot rock, with glowing ember stone. |
| Desert tombs | Loose sand over old sandstone, with bronze, turquoise and gold. |
| Crystal deep | Moss and mud over purple stone, thick with crystals. |
| Moon base | Grey dust over broken rock, with buried ice and star metal. |
| Candy planet | Icing, sponge, chocolate and wafer, with jelly and honeycomb. |

A world is only settings, the same ones the other pages change, so take the
nearest one and make it yours. Untick **Bring its prices, tools and
bags** to keep your own.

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
  "tool": "use_world",
  "arguments": {
    "world": "Ice caverns"
  },
  "expect": {
    "says": "is now Ice caverns",
    "changes": true,
    "game_has": "dig_veins"
  }
}
```
