# Huge battles

Armies of thousands for any Cashel game, in 3D or 2D and in any art style.
Write two armies in plain words and a battle is ready to play in one press:
regiments that march, wheel, charge, hold, tire, lose their nerve, run and
rally. Lead one from above with the mouse, a finger or a gamepad, or from
the middle of it as a hero. The planner shows the game's own field live, with
the real armies on it to drag about, plays the battle out many times to say
who would win, makes the two sides fair, and lets a game write its own
soldiers, formations and rules.

Requires Studio tools 10, sockets 34 and game script API 246 or later.
Everything here is Cashel's own work. See
`NOTICE-cashel.huge-battles.txt` for the licence terms.

## What is in it

The rules know nothing about Cashel. They take plain tables and give plain
tables back, with their own chance and their own maths, so the same battle
can be fought in another engine by writing the thin parts again.

**The battle itself, in any engine**

- `game/book.luau`: the army book. Every stat, 16 kinds of soldier, eight
  formations, and the reader for a game's own.
- `game/core.luau`: the rules. Moving, blows, shots, charges, tiredness,
  nerve, running and rallying, and the computer's battle plans.
- `studio/plan.luau`: armies written in words, how each lines up, and the
  ready-made battles.
- `studio/forecast.luau`: plays a battle out with the same rules, and finds
  the enemy that makes it fair. Its last few lines keep the count in the
  Studio's store.

**The thin layer for Cashel**

- `game/regiment`, `game/battle`, `game/commander`, `game/ground` and
  `game/hero`: the behaviours a game's objects carry.
- `game/field.luau`: joins the rules to the game's objects, ground and
  walls, and gives scripts their orders and spells.
- `game/marks.luau`: the lines and rings drawn under regiments.
- `studio/army.luau` and `studio/scene.luau`: read the open game's battle
  and write changes to it.
- `studio/levels.luau`: a game's levels, one scene each, and the enemy sizes
  that make them as hard as the climb asks for.
- `studio/ground.luau`: the hills and slopes a test battle is played on.
- `studio/battles.json`: the planner's window. `studio/field.json`,
  `new_battle.json`, `line_up.json`, `recruit.json`, `formation.json` and
  `screens.json` beside it are its live views of the game, and
  `studio/stage.luau` is what they share: where each looks from, the lines
  round a regiment, and what a click or a drag on the grass asks for.
- `studio/window.luau`, `studio/say.luau` and `studio/json.luau`: what the
  window shows and how it says it.
- `studio/hud.luau` and `studio/screens.luau`: the battle's screens in five
  looks, as one marked block in the HUD whose `--hb-` variables restyle it.
- `studio/check_battle.luau`: what is in the way of a good battle, for the
  Studio's own checks.

**The tools** the planner's buttons and the assistant share:
`set_up_battle`, `set_regiments`, `arrange_army`, `set_battle`,
`make_soldiers`, `forecast_battle`, `add_battle_screens` and `read_battle`,
and for levels `add_level`, `set_level`, `tune_levels` and `read_levels`.

**The rest**

- `docs/`: the guide, one page for each page of the planner.
- `skills/huge-battles/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.

In 3D each regiment is drawn by the engine's own `ranks` behaviour, which
any other game can use for a crowd in rows. Start with
[Getting started](docs/index.md).
