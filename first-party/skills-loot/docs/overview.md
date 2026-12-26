# Overview

A game with no book yet shows four choices and one button.

- **Fantasy** has swords, bows and spells: a knight, a ranger and a mage.
- **Sci-fi** has guns, gadgets and a turret to unfold: a vanguard, an
  operative and an engineer.
- **Cosy** has gardening, fishing and cooking, and nobody to fight. Its
  heroes have energy and no health.
- **An empty book** has only levels. Fill it in yourself, or tell the
  assistant about your game and let it write the book.
- **How its screens look** is one of the five looks on
  [Screens](screens.md), or the one that suits the set. You can change it
  later.

Beside the choices, a hero of the set uses what it knows by level 10.

Each set is whole: stats, three classes, three skill trees, abilities, gear
and loot that fit together. Change its words and numbers until it is yours.

**Set the game up** gives the game's first player levels, a bag, abilities
and controls, makes an object for every item, and adds the screens. It
makes only what is missing, so pressing it again is safe.

After that the page shows:

- **A line on whether the book fits together.** When something names an
  entry that isn't there, it is listed under **To put right**, with a button
  that opens it.
- **What the book holds.** Press a card to go to its page.
- **Who uses it in this game**: every hero, foe and chest, with its class,
  level and loot table.
- **Give it to something in the game.** Pick an object, then give it levels
  and abilities, or a loot table.

## Making heroes and foes

Pick the **Object** and its **Class** and **Level**, and press **Give it
levels and abilities**. Leave a player's class empty and they pick one as
the game begins. **Varies by up to** gives each copy of a foe a level of its
own, so a crowd isn't all alike.

**How strong** sets its health and damage beside a hero of the same class
and level:

| Choice | Health | Damage |
| --- | --- | --- |
| One of a crowd | 15% | 20% |
| As suits it, for a new foe | 40% | 35% |
| A match for a hero | 100% | 100% |
| Elite | 250% | 60% |
| Boss | 1000% | 80% |

A class only foes can be keeps its own numbers under *As suits it*. For any
other share, set **Health beside a hero** and **Damage beside a hero** in the
object's Level and stats, or ask the assistant.

A foe uses its abilities by itself when it sees someone from another side.
Whether two things are on one side comes from their teams. With no teams,
players are friends of players, and everyone else of everyone else.

## Giving loot

Pick the **Object** and a **Loot table**, and press **Give it this loot**.
**When** is as it is beaten, opened or touched: *As suits it* means beaten
for what has health and opened for what hasn't. **Into** is the ground, its
own chest screen, or straight into the finder's bag.

The same presses, as the assistant makes them:

```cashel-call
{
  "tool": "start",
  "arguments": { "book": "fantasy", "class": "knight", "look": "storybook" },
  "expect": { "changes": true, "game_has": "rpg_book" }
}
```

The window's own buttons press the tool `window`, which opens and saves its
forms. An assistant changes the book with `write_book` instead.

```cashel-call
{
  "start": [{ "edit": "replace_module", "module": "rpg_book", "source": "return { levels = { most = 30 } }" }],
  "tool": "window",
  "arguments": { "do": "edit", "of": "levels" },
  "socket": "popup",
  "expect": { "changes": false }
}
```
