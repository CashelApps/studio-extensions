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
strip (sockets version 18, #5454): the person drags over the land in the
game window, the river's line, banks and way show as they drag, and
letting go carves it. While they drag, the Studio runs the tool as a
try-out with `pointer.preview` true, and it answers only drawings.

The plugin needs Studio tools 4, sockets 18 and game script API 145.

## What is in it

- `studio/carve_river.luau`: the carve tool. The person meets it in the
  River popup, on a chosen terrain's row on the Objects tab and in the
  command palette; the assistant meets it as
  `cashel_river-tools__carve_river`.
- `studio/check_river.luau`: the check tool, which changes nothing.
- `studio/shared/river.luau`: what both tools share: finding the terrain,
  turning a drawn stroke into a path and finding a way down.
- `studio/river.json`: the popup: a Draw a river page with the stage
  beside its sliders and switches, and a Check page whose table lists
  each place the water would run uphill or fall.
- `studio/preview.json`: the stage the person draws the river on, with the
  land as it is beside the land with the river.
- `game/foam.glsl`: the water's surface shader.
- `game/drifts.json` and `game/drifts.luau`: the drift behaviour.
- `skills/river-tools/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.
