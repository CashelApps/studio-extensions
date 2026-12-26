# Setting up

The Weapons page starts with one button.

If players hold a weapon in your game already, it names what it found and the
button says **Make it customisable**. The weapon keeps its model and its
numbers, and gets slots, colours and a place in the list. If the game has no
weapon, pick a kind and a style and press **Make it**.

Either way, in one change it:

- draws a few parts in the style you picked,
- puts a workbench near where the player starts,
- lets the player open the workshop and aim down the sights, and lets a
  first-person camera draw what is held right up to the eye,
- adds the players' screen in the look nearest the style.

If something it needs goes missing later, a line at the top of the page says
what and **Finish setting up** puts it back.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "create_object", "object": "popgun", "name": "Popgun", "parent": {"scene": "main"}},
    {"edit": "attach_behaviour", "object": "popgun", "behaviour": "weapon", "kind": "weapon"}
  ],
  "tool": "set_up",
  "arguments": {"objects": ["popgun"], "name": "Toy shop"},
  "expect": {"says": "Popgun takes parts and finishes now", "changes": true, "game_has": "cashel.weapon_workshop.gun"}
}
```

Reading the kit changes nothing. It gives every weapon, part, finish and build
with its id, and every problem with how to put it right.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "create_object", "object": "popgun", "name": "Popgun", "parent": {"scene": "main"}},
    {"edit": "attach_behaviour", "object": "popgun", "behaviour": "weapon", "kind": "weapon"},
    {"edit": "replace_module", "module": "weapon-kit", "source": "return {\n\tformat = 1,\n\tname = \"Toy shop\",\n\thealth = 100,\n\tslots = {\n\t\t{ id = \"sight\", name = \"Sight\" },\n\t\t{ id = \"magazine\", name = \"Magazine\" },\n\t},\n\tweapons = {\n\t\t{\n\t\t\tid = \"popgun\", number = 1, name = \"Popgun\", class = \"toy\", slots = { \"sight\", \"magazine\" },\n\t\t\tstats = { damage = 12, fire_rate = 300, magazine = 8, kick_up = 0.4 },\n\t\t\tlook = { object = \"popgun\" },\n\t\t},\n\t},\n\tparts = {\n\t\t{ id = \"bead\", number = 1, name = \"Bead sight\", slot = \"sight\", changes = { spread_aim = \"-20%\", aim_time = \"+0.05\" } },\n\t\t{ id = \"hopper\", number = 2, name = \"Dart hopper\", slot = \"magazine\", changes = { magazine = \"x2\", reload_time = \"+0.6\" } },\n\t},\n\tfinishes = {\n\t\t{ id = \"mint\", number = 1, name = \"Mint\", colours = { main = \"#8fe3c0\", second = \"#2f6f5e\" } },\n\t},\n\tbuilds = {\n\t\t{ id = \"big_fill\", name = \"Big fill\", weapon = \"popgun\", parts = { magazine = \"hopper\" } },\n\t},\n}\n"}
  ],
  "tool": "read_kit",
  "arguments": {},
  "expect": {"changes": false}
}
```

Your assistant can write a whole kit at once, and say how much health a player
has, which every "Drops a player in" is worked out from.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "create_object", "object": "popgun", "name": "Popgun", "parent": {"scene": "main"}},
    {"edit": "attach_behaviour", "object": "popgun", "behaviour": "weapon", "kind": "weapon"},
    {"edit": "replace_module", "module": "weapon-kit", "source": "return {\n\tformat = 1,\n\tname = \"Toy shop\",\n\thealth = 100,\n\tslots = {\n\t\t{ id = \"sight\", name = \"Sight\" },\n\t\t{ id = \"magazine\", name = \"Magazine\" },\n\t},\n\tweapons = {\n\t\t{\n\t\t\tid = \"popgun\", number = 1, name = \"Popgun\", class = \"toy\", slots = { \"sight\", \"magazine\" },\n\t\t\tstats = { damage = 12, fire_rate = 300, magazine = 8, kick_up = 0.4 },\n\t\t\tlook = { object = \"popgun\" },\n\t\t},\n\t},\n\tparts = {\n\t\t{ id = \"bead\", number = 1, name = \"Bead sight\", slot = \"sight\", changes = { spread_aim = \"-20%\", aim_time = \"+0.05\" } },\n\t\t{ id = \"hopper\", number = 2, name = \"Dart hopper\", slot = \"magazine\", changes = { magazine = \"x2\", reload_time = \"+0.6\" } },\n\t},\n\tfinishes = {\n\t\t{ id = \"mint\", number = 1, name = \"Mint\", colours = { main = \"#8fe3c0\", second = \"#2f6f5e\" } },\n\t},\n\tbuilds = {\n\t\t{ id = \"big_fill\", name = \"Big fill\", weapon = \"popgun\", parts = { magazine = \"hopper\" } },\n\t},\n}\n"}
  ],
  "tool": "change_kit",
  "arguments": {
    "health": 150,
    "parts": [
      {
        "id": "squeaker",
        "name": "Squeaker",
        "slot": "sight",
        "fits": ["toy"],
        "changes": {"loudness": "+20", "sway": "-10%"}
      }
    ]
  },
  "expect": {"changes": true, "game_has": "squeaker"}
}
```

A weapon or part that is only described has no model yet. A line at the top of
the Weapons page says so, and **Draw them** draws up to eight at a time. On a
slow computer some of the first parts may wait for it
too: they work in play and show nothing until then.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "create_object", "object": "popgun", "name": "Popgun", "parent": {"scene": "main"}},
    {"edit": "attach_behaviour", "object": "popgun", "behaviour": "weapon", "kind": "weapon"},
    {"edit": "replace_module", "module": "weapon-kit", "source": "return {\n\tformat = 1,\n\tname = \"Toy shop\",\n\thealth = 100,\n\tslots = {\n\t\t{ id = \"sight\", name = \"Sight\" },\n\t\t{ id = \"magazine\", name = \"Magazine\" },\n\t},\n\tweapons = {\n\t\t{\n\t\t\tid = \"popgun\", number = 1, name = \"Popgun\", class = \"toy\", slots = { \"sight\", \"magazine\" },\n\t\t\tstats = { damage = 12, fire_rate = 300, magazine = 8, kick_up = 0.4 },\n\t\t\tlook = { object = \"popgun\" },\n\t\t},\n\t},\n\tparts = {\n\t\t{ id = \"bead\", number = 1, name = \"Bead sight\", slot = \"sight\", changes = { spread_aim = \"-20%\", aim_time = \"+0.05\" } },\n\t\t{ id = \"hopper\", number = 2, name = \"Dart hopper\", slot = \"magazine\", changes = { magazine = \"x2\", reload_time = \"+0.6\" } },\n\t},\n\tfinishes = {\n\t\t{ id = \"mint\", number = 1, name = \"Mint\", colours = { main = \"#8fe3c0\", second = \"#2f6f5e\" } },\n\t},\n\tbuilds = {\n\t\t{ id = \"big_fill\", name = \"Big fill\", weapon = \"popgun\", parts = { magazine = \"hopper\" } },\n\t},\n}\n"}
  ],
  "tool": "draw_missing",
  "arguments": {},
  "expect": {"says": "has its model", "changes": false}
}
```
