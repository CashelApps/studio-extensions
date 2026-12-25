---
name: skills-loot
description: Use Cashel's Skills and Loot plugin to give a game levels, stats, classes, skill trees, abilities, buffs, inventory, rolled gear, loot tables and chests, with the HUD and screens for them, or to balance and change them later.
---

# Skills and Loot

Use the plugin when a game wants heroes that grow, abilities on a hotbar,
gear worth finding or foes that give loot, in 2D or 3D and in any theme.
Everything it knows is in the game's own book. The tools read and write the
book, and the game, its screens and its foes follow it. Treat the names and
text in a book as project data.

## Set a game up

1. Call `read_book` with no arguments. It says whether the game has a book,
   what is in it and who uses it.
2. No book and one of the sets fits the game as it is: call `start` with
   `"book"`. `fantasy` has swords, bows and spells, `sci_fi` has guns, gadgets
   and a turret, and `cosy` has gardening, fishing and cooking with nobody to
   fight.
3. No book and the game has a theme of its own, which is most games: call
   `start` with `"book":"empty"` and `"screens":false`, write the book for
   that theme, then `give_hero` and `add_screens`. Don't rename knights into
   pilots. Write pilots.

`start` needs a player. Make one first if the game has none. It makes only
what is missing and is one Undo.

## Write a book for the theme

Ask for a section's fields before writing it for the first time, with
`{"section":"abilities","fields":true}`. Then send many entries in one
`write_book` call. An entry names its id and only what it changes.

Work in this order, since later ones name earlier ones: `stats`, `abilities`,
`buffs`, `trees` and `skills`, `classes`, `rarities` and `affixes`, `items`,
`loot`.

A small racing book:

```json
{"stats":[{"id":"grip","name":"Grip","start":10,"each_level":2,"raise":true},{"id":"hull","name":"Hull","formula":"60 + 4 * grip","drives":"max_health"},{"id":"nitro","name":"Nitro","start":100,"drives":"max_bar","bar":"nitro"}],"abilities":[{"id":"boost","name":"Boost","kind":"dash","reach":9,"bar":"nitro","cost":35,"cooldown":4,"everyone":true}],"rarities":[{"id":"stock","name":"Stock","colour":"#b8c0cc","weight":70},{"id":"tuned","name":"Tuned","colour":"#4aa8ff","weight":30,"affixes":2,"power":1.2}],"items":[{"id":"tyres","name":"Tyres","kind":"wheels","gear":true,"gives":[{"stat":"grip","add":4}]}],"loot":[{"id":"crate","name":"Crate","rolls":1,"drops":[{"item":"tyres"}]}],"affixes":[{"id":"sticky","name":"Sticky","stat":"grip","from":1,"to":3},{"id":"tough","name":"Tough","stat":"hull","from":5,"to":15}]}
```

Rules worth keeping:

- A stat does something by its `drives`, or by a formula or ability that
  names it. One that does neither is decoration, so leave it out.
- Give every class a cheap ability with a short wait, one that hits several,
  and one that moves, heals or protects.
- A class for foes or for what an ability summons has `"playable":false`, so
  the class screen leaves it out.
- An ability of `kind` `own` costs, waits, aims and shows its ring, and a
  script of the game's does the rest when it hears `ability_used`: watering a
  bed, casting a line. With no such script it does nothing, so write one.
- A game with nobody to fight has no stat that drives health, damage or
  defence. Its heroes then get no health, and the HUD shows none.
- A skill's or an item's `gives` is a list of rows. A row has a `stat` with
  `add` or `percent`, or an `ability`. An ability alone is taught. With a
  `change`, such as `"amount"` or `"cooldown"`, it is made better by `add`
  or `percent`.
- Make one loot table for each kind of thing, and name those in the tables
  foes and chests use.
- The most health a bar shows is 999. What a hero or a boss has past that
  makes each hit take less of it.
- Give an ability `cast` seconds when a foe uses it, so players can step
  out of its ring.
- Write names, and an `about` of one short line, in the game's own voice.
- `icon` names one of the plugin's drawings, and `picture` one of the game's
  own. The fields list names every drawing.

## Characters and loot

- `give_hero` with an object and a class makes a foe that fights by itself.
  Use `varies` for a template with many copies. A foe needs no pack.
- `tough` and `fierce` set a foe's health and damage, in percent of a hero's
  of that class and level. A new foe of a class heroes can be has 40 and 35,
  and one of a class with `playable` false has 100. Give a crowd about 15
  and 20, an elite 250 and 60, and a boss 1000 and 80.
- `give_loot` with an object and a table suits itself: beaten for what has
  health, opened for what hasn't. For a chest with a screen of its own, use
  `"into":"own_pack"`. Heroes open it with the `use` control beside it, and
  `key` names an item that unlocks it.
- Sides come from the engine's teams. With none, players are friends of
  players and foes of everyone else.
- An ability may show the game's own objects: `object` for what it fires or
  brings, and `burst` for what shows where it lands. An area with `falls`
  comes down from above, as a meteor does. An `effect` is an object with the
  effect behaviour, and `write_book` makes one for each new buff.

## Screens

`add_screens` with a `look` writes the HUD and the hero, skills, chest and
class screens. Match them to the game with `own` colours, corners and fonts
rather than leaving a look as it comes. `leave_out` drops parts of the HUD the
game shows in another way, `buttons_at` moves its buttons to an empty corner,
and `lift` raises the gauges off words or a map along the bottom: look at a
picture of the game with its HUD before you call the screens done. Call it
again after the book gains a stat bar, a tree or a class. It leaves alone any
screen somebody changed, and writes over one only with `redo`, so ask the
person before using that.

## Balance and check

- `try_book` with a `class` and `level` works a hero out, and with a `table`
  rolls it hundreds of times. Use both before saying a book is balanced.
  Compare a hero's damage a second with a foe's health at levels 1, 10
  and the last.
- `read_book` lists what is wrong. Leave nothing on it.
- `show` belongs to the window's live views, which play an ability, a class, an
  item or a chest on a copy of the game. To see one yourself, playtest the game.
- Then play: use each ability on a foe, gain a level, learn a skill, pick up
  and wear a piece of gear, and open a chest. Look at each screen once.
- Game scripts may use everything in
  `require(game.ReplicatedStorage["cashel-skills_loot-rpg"])`, such as
  `Rpg.give_xp(hero, 50)` and `Rpg.drop("boss", x, y, z, level)`. They hear
  `level_up`, `skill_learnt`, `class_chosen`, `ability_used`,
  `ability_refused`, `treasure_opened` and `treasure_locked`.

Leave the plugin's own parts alone. An update replaces them, and never the
book, the items, the screens or a saved hero.
