# Melee combat

Hand-to-hand fights for any Cashel game: 3D, side-on or from above, with a
model, a sprite or a plain box. One press gives the player light, heavy and
special attacks that string into combos, with blocks, parries, dodges,
stamina and lock-on. Rivals reel, fall and fly, and partners stand in for
practice. Weapons are assets of the game: a forge draws ten kinds from a few
choices, a model you bring in is measured and fitted to the hand, and a
player can carry several and change between them. A combo editor draws which
move follows which and plays the result on a copy of the game.

Requires Studio tools 17, sockets 33 and game script API 251 or later.
See `NOTICE-cashel.melee-combat.txt` for the licence terms.

## What is in it

- `game/core.luau`: the rules. It reads a move set from its words, says what
  a fighter may do next and what a blow does to whoever it meets. It holds
  the eleven styles and the 24 kinds of blow, and knows nothing of any engine.
- `game/poses.luau`: where the hands, feet, head and blade are at each moment
  of a move, also free of any engine.
- `game/layer.luau`: the thin layer that joins the rules to a Cashel game:
  aiming, walking up, hitting, sounds and lock-on.
- `game/fighter.luau` and `game/fighter.json`: the Melee fighter behaviour.
- `game/looks.luau` and `game/looks.json`: the Fight looks behaviour, which
  draws the weapon, the swings, bursts, guards and the lock-on mark, poses
  the skeleton or plays its clips, and shakes the camera.
- `game/weapon.json` and `game/weapons.luau`: the Weapon kind of asset, how
  one is read and how it lies in a hand.
- `game/contract.luau`: the `melee` contract other scripts and plugins use.
- `studio/popup.json` and `studio/moves_bar.json`: the popup's pages.
- `studio/combos.json`: the combo editor's cards. `studio/moves.luau` turns
  the drawing into words and back.
- `studio/practice.luau`: puts the fighters the pages watch on a copy of the
  game. The seven `studio/*_stage.json` files are the views that play it: a
  style, a fighter, a Weapon, a string or a move, a blow, a bout and the
  bars.
- `studio/bars.luau` and `studio/bouts.luau`: the bars and the two sides of a
  bout, shared by the tools that make them and the views that show them.
- `studio/weapon.json` and `studio/weapon_shape.json`: what an open Weapon
  shows, its fields and the form that shapes it.
- `studio/forge.luau` and `studio/forge_recipe.luau`: the forge, which turns
  a few choices into a model and a picture.
- `studio/fitting.luau` and `studio/fit_recipe.luau`: finding the handle, the
  tip and the edge of a model somebody brought in.
- `studio/armoury.luau`: what the weapon tools share.
- `studio/frames.luau`: frame data and whole bouts, worked out with
  `game/core.luau` and no game.
- The other files in `studio/`: one file for each tool, with its input.
- `skills/melee-combat/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.

See [Getting started](docs/index.md) for examples.
