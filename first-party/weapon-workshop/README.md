# Weapon Workshop

A workbench for any game with something that shoots. Players take their
weapon apart, swap its sight, barrel, grip, magazine and stock, colour it, and
feel each change in how it kicks, aims, handles and reaches. The bench shows
what a part would do before it goes on. It suits a service rifle, a ray gun or
a foam dart blaster, in first person, third person and flat games.

Makers get a workshop too, with four pages that work the same way: a list, the
real weapon in their own game and a few controls. One button makes a game's
own weapons customisable, or draws a first one in any of six styles.

Requires Studio tools 17, sockets 28 and game script API 230 or later.

## What is in it

The rules know no engine. The files beside them join the rules to Cashel.

- `game/rules.luau`: what fits, what each part changes, ratings, damage over
  distance, time to bring a player down, and share codes. It takes tables and
  gives tables. [The kit's format](docs/format.md) says what it reads.
- `game/bench.luau` and `game/mounts.luau`: what the bench's screen shows for a
  build, and where each part sits. They know no engine either.
- `game/workshop.luau` and the behaviours `gun`, `part`, `player`, `table`,
  `find` and `blaster`: the thin layer that hangs parts, paints finishes and
  hands a weapon its numbers in Cashel. The plugin's file has a recipe for
  each, for another engine's copy to follow.
- `format/vectors.json`: the answers the first three must give, and
  `format/scenes.json`: twelve short plays for the thin layer. A copy that
  passes both [is right](docs/format.md#another-engine).
- `studio/popup.json` and the four stages: the makers' workshop, with its
  four pages.
- `studio/tools/`: its tools, which the assistant uses too.
- `studio/recipe.luau` and `studio/shapes.luau`: the shapes of nine kinds of
  weapon, seventeen kinds of part and a bench, each drawn from numbers and a
  seed. No ready-made model comes with it.
- `studio/bench_screen.luau`: writes the players' screen in five looks.
- `skills/weapon-workshop/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.

See [Weapon Workshop](docs/index.md) to start.
