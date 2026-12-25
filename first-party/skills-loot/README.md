# Skills and Loot

A Cashel plugin that gives any 2D or 3D game levels, stats, classes, skill
trees, abilities, lasting effects, rolled gear and loot tables, with the
screens to play them on and a window to design them in.

- `game/rules.luau` is the one place the rules live: what a book may hold, and
  how stats, levels, skills, rarities and loot work out. It calls nothing of
  Cashel's, so it could run in any engine that runs Luau. The game, the window
  and the tools all use this same file, so a number the window shows is the
  number the game plays.
- The rest of `game/` is the thin layer that carries those rules into Cashel:
  six behaviours, the modules they share and three shaders for rings, glows
  and beams. `game/rpg.luau` is what a game's own scripts call.
- `studio/` holds the nine tools, the window (`popup.json`, with
  `abilities.json`, `try.json` and `screens.json` for its fuller pages), the
  starting books in `studio/books/`, and `studio/screens/`, which writes the
  game's screens in one of five looks.
- `studio/stages/` holds the window's live views. Each runs the tool `show` on
  a copy of the game: `studio/practice.luau` clears the copy and builds a
  plain ground with a hero, straw dummies or a chest, and
  `studio/practice_script.luau` is the script that plays on it.
- `pictures/` holds the window's drawings. `scripts/skills_loot_pictures.mjs`
  draws them from `studio/screens/icons.luau`, so the window and the game show
  the same ones.
- `skills/skills-loot/SKILL.md` teaches the assistant to use it, and `docs/`
  is the guide a person reads.
- `tests/` holds the plugin's own tests, which the Studio's Test plugin runs.

What a person makes lives in their game, never in the plugin's parts: the book
is the game's module `rpg_book`, the items are the game's objects and the
screens are the game's screens. An update replaces the parts and leaves all of
that alone.

A hero's state is packed small, because a behaviour may share 16 numbers:
skill ranks go 15 to a number and raised stats 5 to a number, each at the place
its own `n` gives it. The book keeps those numbers and never gives one out
twice, so a book that changes its order or drops a skill still loads an old
hero. Items are saved by their ids.
