# River Tools

Draw a river on a 3D terrain, or ask the assistant to draw it. River Tools carves its bed,
fills it with flowing water, shapes its shores and sets how fast it runs.
A foam shader whitens fast and shallow water, a drift behaviour turns
floating things to face downstream as the current carries them, and a
check finds where a river would run uphill.

With foam on, the Carve river tool takes the shader into the game and
puts it on the water in the same change as the river. The stage preview
and its Make button use any foam shader already in the game.

The River brush (Shift+R) is the same tool on the game window's tool
strip (sockets version 18): the person drags over the land in the
game window, the river's line, banks and way show as they drag, and
letting go carves it. While they drag, the Studio runs the tool as a
try-out with `pointer.preview` true, and it answers only drawings.

Find rivers shows where the land's own rivers would run, as arrows over
the whole scene, and carves the one the person picks. After each
change the assistant makes to the game, the plugin's own check says where
the change left the last river running uphill. How much foam a river has
is a knob on the plugin's own shader (`foam_amount`), which
`tune_game_settings` tries, times and compares.

The plugin needs Studio tools 14, sockets 21 and game script API 145.

## What is in it

- `studio/carve_river.luau`: the carve tool. The person meets it in the
  River popup, on a chosen terrain's row on the Objects tab and in the
  command palette; the assistant meets it as
  `cashel_river-tools__carve_river`.
- `studio/check_river.luau`: the check tool, which changes nothing.
- `studio/find_rivers.luau`: the tool that finds where rivers would run,
  which changes nothing.
- `studio/river_still_runs.luau`: the check that runs by itself after the
  assistant's changes (`checks.edits`).
- `studio/shared/river.luau`: what the tools and the check share: finding
  the terrain, turning a drawn stroke into a path, finding a way down,
  where the ground climbs, and the arrows along a river.
- `studio/river.json`: the popup: a Draw a river page with the stage
  beside its sliders and switches, a Find rivers page, and a Check page
  whose table lists each place the water would run uphill or fall.
- `studio/preview.json`: the stage the person draws the river on, with the
  land as it is beside the land with the river, and arrows along it.
- `studio/survey.json`: the stage of the whole scene, which shows no one
  object, with an arrow along each river the land would make.
- `game/foam.glsl`: the water's surface shader.
- `game/drifts.json` and `game/drifts.luau`: the drift behaviour.
- `skills/river-tools/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.
