# Try it

Numbers are hard to picture. This page works a hero out and rolls a table,
and plays them both while you watch.

## A hero

Pick a **Class** and a **Level**, and add what they are **Wearing**. The page
shows their health, damage and every other stat, with each ability's damage,
cost and wait. The two charts show health and damage a second at every level,
so you can see where a hero falls behind. In a game where nobody fights they
show the two stats that grow the most instead.

The hero has learnt what its skill points would buy by that level. Beside its
numbers it wears what you picked and uses all it knows, one after another, on
straw dummies with half as much health as it has.

## Its loot

Pick a **Loot table**, a **Level** and how much **Luck** the finder has. The
page rolls the table 400 times and shows how often each rarity and each item
came up. **One of them, opened** shows what one chest held, with the names
and numbers a player would see. **Open another** rolls again. The chest beside
them opens on another roll every few seconds.

## What to look for

- A foe's health should last a few hits of a hero of its own level. Give the
  foe a class, and look at its health beside the hero's damage a second.
- The best rarity should feel rare, and still turn up in an evening of play.
- When most rolls give nothing, look at the table's **Weight of nothing**.

The same page for the assistant:

```cashel-call
{
  "start": [
    { "edit": "replace_module", "module": "rpg_book", "source": "return { stats = { { id = \"health\", name = \"Health\", start = 80, each_level = 10, drives = \"max_health\" } }, classes = { { id = \"pilot\", name = \"Pilot\" } } }" }
  ],
  "tool": "try_book",
  "arguments": { "class": "pilot", "level": 5 },
  "expect": { "changes": false, "says": "Pilot" }
}
```

What the window's live views play is laid out by the tool `show`, on a copy
of the game that is thrown away. The Studio tells it so in what it is handed,
as `trying`. Run any other way it changes nothing, so an assistant that wants
to see an ability plays the game itself.

```cashel-call
{
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" },
    { "edit": "replace_module", "module": "rpg_book", "source": "return { stats = { { id = \"health\", name = \"Health\", start = 80, drives = \"max_health\" } }, abilities = { { id = \"zap\", name = \"Zap\", kind = \"chain\", amount = 12, reach = 8, jumps = 2, everyone = true } }, classes = { { id = \"pilot\", name = \"Pilot\" } } }" }
  ],
  "tool": "show",
  "handed": { "trying": true },
  "arguments": { "of": "class", "id": "pilot", "level": 5 },
  "expect": { "changes": true, "says": "Pilot uses Zap" }
}
```
