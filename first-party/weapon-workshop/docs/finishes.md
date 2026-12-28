# Colours

A weapon wears a set of two colours and, if you like, a third for its lights.
The whole weapon wears it, parts and all: each part takes the main or the
second colour, and glass and rubber stay as they were made. The kit and its
tools call a set a finish.

**New colours** adds a set that goes together. Your assistant can add a few at
once.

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
  "tool": "suggest_finishes",
  "arguments": {"count": 3, "lights": true, "seed": 5},
  "expect": {"says": "Added", "changes": true}
}
```

Change the colours and the weapon follows. Under **More**, a set can lie over
one of the game's own materials, for wood, brushed metal or anything else you
have, and can wait for a level, a price or to be found.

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
  "tool": "save_finish",
  "arguments": {"f_id": "mint", "f_main": "#9ff0d0", "f_price": 50},
  "expect": {"says": "Mint", "changes": true, "game_has": "#9ff0d0"}
}
```

A weapon shaped here has a piece for its second colour. To give one of your own
the same, put the piece inside the weapon's object, set its **Hangs on bone** to
any point of the weapon's model so it moves with it, and add **Workshop part**
with **Paint with its weapon** set to `second`.
