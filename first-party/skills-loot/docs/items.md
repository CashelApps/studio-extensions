# Items

An item here goes with an object of the same id in your game that can be
picked up. **New item** makes that object for you, and you can swap its
model for your own at any time.

- **Kind** is what it is, for [affixes](rarities.md): `weapon`, `head`,
  `ring`.
- **Each one rolls a rarity and affixes of its own** makes it gear: no two
  are alike. Leave it off for potions, coins and materials, which stack.
- **Damage** is what a weapon adds to its holder's hits. **More each level**
  is for one found deeper in.
- **What it gives while worn** is a list like a [skill's](trees.md#a-skill):
  points or percent of a stat, or something about an ability.
- **That grows each level by** makes a level 20 one stronger than a level 1
  one.
- **Always this rarity** is for a named treasure.
- **Needs level** and **Only for these classes** say who can use it.
- **Worth** is what a trader would give for a plain one.

Above the form the item lies as it drops, at each rarity it comes in, with
its own glow and beam. **A few of them, as they could drop** rolls it at each
rarity, so you see the names and numbers a player will.

Bags and worn slots are your player's pack, so a game that has one already
keeps it.

An item and a table that gives it, as the assistant writes them. Each entry
names its id and only what it changes:

```cashel-call
{
  "start": [
    { "edit": "replace_module", "module": "rpg_book", "source": "return { stats = { { id = \"speed\", name = \"Speed\", start = 100, drives = \"speed\" } } }" }
  ],
  "tool": "write_book",
  "arguments": {
    "items": [
      { "id": "turbo", "name": "Turbo", "kind": "engine", "gear": true, "gives": [{ "stat": "speed", "percent": 8 }], "price": 120 }
    ],
    "loot": [
      { "id": "crate", "name": "Parts crate", "rolls": 1, "drops": [{ "item": "turbo" }] }
    ]
  },
  "expect": { "changes": true, "game_has": "Parts crate" }
}
```
