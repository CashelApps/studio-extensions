# Loot tables

A loot table is what beating, opening or touching something gives.

- **Experience** is a number or a [formula](formulas.md) of the level of what
  held it, such as `10 + 5 * level`.
- **Times it picks** is how many picks it makes. **Weight of nothing** is how
  often a pick gives nothing.
- **What it gives** lists the things it picks from. Each has a **Weight**: a
  row of 20 comes up twice as often as a row of 10.
- **Every time** gives a row on top of the picks, always.
- **From** and **To** say how many. **From level** keeps a row for deeper
  places, and **At least** gives gear of a rarity or better.

A row can be another table. Make one table for any weapon and name it in
ten others, and a new sword is added in one place.

The percentages follow as you type, and the chest above the form opens again
and again on what one roll gives. [Try it](try.md) rolls the table
hundreds of times.

Give a table to a foe or a chest on
[Overview](overview.md#giving-loot), or from the object's own buttons:

```cashel-call
{
  "start": [
    { "edit": "create_scene", "scene": "cave", "name": "Cave" },
    { "edit": "create_object", "object": "barrel", "name": "Barrel", "parent": { "scene": "cave" } },
    { "edit": "replace_module", "module": "rpg_book", "source": "return { items = { { id = \"coin\", name = \"Coin\" } }, loot = { { id = \"purse\", name = \"Purse\", rolls = 1, drops = { { item = \"coin\", from = 1, to = 5 } } } } }" }
  ],
  "tool": "give_loot",
  "arguments": { "object": "barrel", "table": "purse", "when": "touched" },
  "expect": { "changes": true, "game_has": "purse" }
}
```

## Chests

Standing by a chest shows **Open** over it with the key that opens it. That is
the game's `use` control, E on a keyboard. A click or a tap on the sign works
too.

- **Into the world** throws the loot on the ground round the chest, once.
- **Into its own pack** opens the chest screen, where the hero takes what
  they want and may leave things behind. It opens again as often as they like.
- **Key** names an item. The sign says **Locked** until the hero has one, and
  opening takes it from their bag. A gate, a boss's hoard or a merchant's
  strongbox can all want the same key.

A chest whose model or sprite has an animation called `open` plays it once as
it opens and stays open. **Opens with** on the object names another.

A lid or a door that the game already opens with **Used as** gives its loot as
it opens, so the sign stays off. **Opened by hand** on the object's own
settings turns the sign on or off.

```cashel-call
{
  "start": [
    { "edit": "create_scene", "scene": "cave", "name": "Cave" },
    { "edit": "create_object", "object": "vault", "name": "Vault", "parent": { "scene": "cave" } },
    { "edit": "replace_module", "module": "rpg_book", "source": "return { items = { { id = \"coin\", name = \"Coin\" }, { id = \"rusty-key\", name = \"Rusty key\", kind = \"key\" } }, loot = { { id = \"hoard\", name = \"Hoard\", rolls = 1, drops = { { item = \"coin\", from = 50, to = 90 } } } } }" }
  ],
  "tool": "give_loot",
  "arguments": { "object": "vault", "table": "hoard", "into": "own_pack", "key": "rusty-key" },
  "expect": { "says": "Rusty key", "changes": true, "game_has": "rusty-key" }
}
```
