# Arena

An arena is the space a fight is fought in. It starts the fight as a
player walks in, shuts round them, brings the waves in one after another,
and opens again when the fight is won. If everybody in it falls or
leaves, the fight is set up again as new.

- **Across** and **Deep** are its size. In a side-on game the second one is
  its height.
- **Starts**: when a player walks in, as the game begins, or when a script
  says so.
- **Walls that shut**: they rise out of the ground, or fade in where a
  game is seen from above. Off, players can walk away.
- **Can be fought again**: a fight that was won starts afresh once
  everybody has left.

Click on the ground in the preview to put it there. An arena you make for
a fight that has one replaces it.

An arena brings in the fighters that stand inside it and have its fight,
and the waves of the book. With neither, there is nobody to beat and it is
won as soon as it starts; the [Check](check.md) page says so.

```cashel-call
{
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
      "value": {
        "int": 1
      }
    },
    {
      "edit": "replace_module",
      "module": "encounters",
      "language": "luau",
      "source": "return {\n\tbook = 1,\n\tfighters = {\n\t\twarden = {\n\t\t\tname = \"The Warden\", role = \"boss\", health = 300,\n\t\t\tphases = { { name = \"Calm\" }, { name = \"Furious\", at = 0.5, speed = 1.3 } },\n\t\t\tattacks = {\n\t\t\t\t{ id = \"slam\", name = \"Slam\", shape = \"circle\", at = \"ahead\", radius = 2.6, far = 5, warn = 0.4 },\n\t\t\t\t{ id = \"charge\", name = \"Charge\", shape = \"line\", at = \"ahead\", length = 11, width = 2, near = 4, far = 11, warn = 1.2 },\n\t\t\t},\n\t\t},\n\t\thusk = { name = \"Husk\", role = \"helper\", health = 20, attacks = { { id = \"snap\", name = \"Snap\", radius = 1.6, far = 1.5, warn = 0.9 } } },\n\t},\n\tfights = {\n\t\tgate = { name = \"The gate\", waves = { { { fighter = \"warden\", count = 1 } } } },\n\t},\n}\n"
    }
  ],
  "tool": "make_arena",
  "arguments": {
    "fight": "gate",
    "wide": 18,
    "round": true,
    "x": 0,
    "y": 0
  },
  "expect": {
    "changes": true,
    "says": "The gate",
    "game_has": "cashel.boss_fights.arena"
  }
}
```
