# Boss Fights

A Cashel plugin for bosses and smart enemies in any 2D or 3D game: phases,
attacks warned on the ground before they land, enemies that take turns,
arenas with gates and waves, traps and a boss bar. A window with a live
preview changes all of it, and a check finds what no player could dodge.

- `game/rules.luau` is what decides. Who attacks, when a phase starts,
  where a warning lies, who is inside it, and how often a player would win:
  plain Lua that knows no engine. The game, the Studio tools and the tests
  all use this one file, so what the window says is what the game plays.
- `game/fighter`, `mark`, `arena` and `boss_bar` are the game parts, a thin
  layer between the rules and the engine. `game/stage.luau` is what they
  share. `game/encounter.luau` is what a game's own scripts call.
- `game/warning.glsl` and `barrier.glsl` draw the ground and the gates.
- `studio/` holds the tools, the window (`fights.json`) and its stages: where
  a fight, an arena or a trap is placed with a click, and where the open
  attack, phase, fighter or fight plays live. `rehearse.luau` sets those up on
  a copy of the game and `stand_in.luau` is the player's double they fight.
- `portable/` holds what a copy for another engine is tested with, and
  [how to use it](portable/README.md).
- `skills/boss-fights/SKILL.md` teaches the assistant to use it.
- `tests/` holds the plugin's own tests, which the Studio's Test plugin runs
  with every example in `docs/`. See [Getting started](docs/index.md).

A game's fights live in one module, `encounters`. It is a plain table of
names and numbers. Parts read it as they play, so changing a number changes
the fight without touching the scene.

A fighter keeps what it is doing in its own state: a few numbers that the
engine saves, sends and rolls back with everything else. A script keeps
nothing between calls. Every pick is made from what it sees and the
game's own shared chance, so all players see the same fight.

Rays meet nothing in a flat game, so there a fighter sees and shoots through
walls.
