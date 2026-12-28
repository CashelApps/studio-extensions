# Parts

A part goes in one slot and changes numbers, looks, or both. Pick one in the
list to see it on a weapon beside a [target](weapons.md#the-target), with what
it changes on the right.

**New part** draws up to eight at once from seventeen kinds, or makes one from
an object of the game's own: a bayonet, a tuning fork, a balloon.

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
  "tool": "shape_part",
  "arguments": {"kinds": ["scope", "charm"], "style": "toy", "seed": 2},
  "expect": {"changes": true, "game_has": "scope"}
}
```

## What it changes

Pick a number and say how it changes:

| Write | It does |
| --- | --- |
| `+5` or `-0.1` | adds or takes away |
| `+10%` or `-10%` | adds or takes a share |
| `x2` | multiplies |
| `=4` | sets it, whatever it was |
| `on` or `off` | turns a switch, such as keeping firing |
| `burst` | picks how it fires |

Parts work in that order: what sets comes first, then what adds, then every
share. So the order players put them on never matters.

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
  "tool": "save_part",
  "arguments": {"as": "new", "p_name": "Long hopper", "p_slot": "magazine"},
  "expect": {"says": "Long hopper is in the kit", "changes": true, "game_has": "long_hopper"}
}
```

The target follows before you save: a bright mark for each shot with the part
on, and a pale one for each without it. **Shown on** picks the weapon.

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
  "tool": "rate_part",
  "arguments": {"p_id": "hopper", "p_stat1": "magazine", "p_change1": "x3"},
  "expect": {"changes": false}
}
```

## Where it sits

**Move it** opens the weapon with handles on the part. Drag, turn or size it,
then press **Make it in the game**. Every weapon like that one wears the part
there from then on, and the stand stays in the game as a showpiece.

## What it fits

These are under **More**.

- **Only for** names weapons, classes or tags. Empty is every weapon with
  that slot.
- **Brings its own slots** gives the weapon more places while it is on, such
  as a rail with room for a light.
- **Needs** keeps it off until something else is there.
- **Can't be on with** keeps two parts, or a part and a whole slot, apart.

When a part goes, whatever needed it comes off too, and the bench says so
before the player presses.

**Add a kind of slot** makes a place of your own, such as a core or a string.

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
  "tool": "save_slot",
  "arguments": {"name": "Core", "weapons": ["popgun"]},
  "expect": {"says": "Core", "changes": true, "game_has": "core"}
}
```

## How players get it

A part is theirs from the start unless you ask for a level, a price or for it
to be found, under **More**. **Hide it in the world** puts one where players can pick it up.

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
  "tool": "place",
  "arguments": {"what": "part", "gives": "hopper"},
  "expect": {"says": "Dart hopper", "changes": true}
}
```

**Take out** takes it off every weapon and ready-made build that has it.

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
  "tool": "remove_item",
  "arguments": {"kind": "part", "id": "hopper"},
  "expect": {"says": "Dart hopper is out of the kit", "changes": true}
}
```
