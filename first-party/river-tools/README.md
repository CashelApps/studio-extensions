# River Tools

Draw a river on a 3D terrain or a 2D game's tile map, or ask the assistant
to draw it. River Tools carves its bed, fills it with flowing water, shapes
its shores and sets how fast it runs.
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

In a 2D or tile game the same tools lay the game's own water and
shore tiles along the river's line, never tiles of the plugin's, and set
the map's `flow_path` so the current follows the bends. They paint with
`paint_tiles`, which every plugin has. A map seen from above takes the
river in place; solid ground seen from the side is dug out and its water
laid on a tile map of its own.

The plugin needs Studio tools 20, sockets 21 and game script API 145.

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
- `studio/shared/tiles.luau`: the same for a 2D game: which tile map the
  river's line lies on, how the game is seen, what the river lays, its
  current's course, and what the check looks for there.
- `studio/tiles.json` and `studio/tiles_preview.json`: the popup's Draw in
  tiles page and its stage. It is a page of its own because a stage hands
  the tool its own panel's values, and a tile river's widths are tiles.
- `studio/river.json`: the popup: a Draw a river page with the stage
  beside its sliders and switches, a Find rivers page, and a Check page
  whose table lists each place the water would run uphill or fall.
- `studio/preview.json`: the stage the person draws the river on, with the
  land as it is beside the land with the river, and arrows along it.
- `studio/survey.json`: the stage of the whole scene, which shows no one
  object, with an arrow along each river the land would make.
- `game/foam.glsl`: the water's surface shader.
- `game/drifts.json` and `game/drifts.luau`: the drift behaviour.
- `game/floats_along.json` and `game/floats_along.luau`: what carries a 2D
  game's leaf, log or empty boat down its river, which has no floating of
  the engine's own.
- `skills/river-tools/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.
