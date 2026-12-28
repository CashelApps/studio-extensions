---
name: toon-looks
description: Give a 3D game a toon, anime, cartoon, comic, storybook, pencil sketch or clay look in one change, tune it, price it and take it off. Use when a person asks for a cel-shaded, toon, anime, cartoon, comic, hand-drawn, sketched, painted or claymation look on a 3D game, or for ink lines or outlines round its models.
---

# Toon Looks

Toon Looks styles a whole 3D game in one change that one Undo takes back.
It reads the game and styles what it finds, so it works on any 3D game:

- **Materials** of kind standard, lambert, phong or toon, with no shader of
  their own, turn `toon` and wear the pack's cel shader: light in flat
  bands, a coloured shade, a rim on the lit edge and one hard shine. Each
  keeps its own colour and pictures.
- **Plain built-in shapes** (box, sphere, capsule, plane) with no material,
  script or ground of their own wear one toon paint for each colour, so
  alike shapes still draw together.
- **The world, and each camera that draws its own screen effects**, get
  the pack's screen effects after the game's own: ink lines on every
  model's edges and folds (imported models too), colour steps, and
  printed dots or pencil hatching in the shade. A world or camera draws at
  most four, and the game's own come first.
- **The world's outlines** go on in the ink's colour, at the width asked.

It leaves alone what it can't style without changing how the game plays
or looks elsewhere: an imported model keeps its own materials (the ink
lines and colour steps still reach it), a shape that runs its own script
keeps its plain look so the script can still recolour it, and
see-through materials, materials that show a screen and shapes that are
bound or sit on ground stay as they are. A painted shape that later gets
a script, a binding, ground or a see-through look goes back to its plain
look the next time a look is pressed. It says what it left in its answer.

## The tools

- `cashel_toon-looks__apply_look` with `{"preset": "<look>"}`: `anime`,
  `cartoon` (bold cartoon), `comic`, `storybook`, `sketch` or `clay`. With
  `"preset": "custom"` it takes the values below, and any it is not given
  take the bold cartoon's. Pressing it again changes the look in place;
  it never stacks.
- `cashel_toon-looks__price_look` with the same input: draws the game as
  it starts with and without that look, changing nothing, and says what
  it costs a frame. Price a look before putting it on a big, busy game.
  On a game that already wears a look it compares the new look with the
  one it wears now. A look that changes more than 256 things in one game
  is too big to price this way. For an approved change, run
  `measure_game_frames` before and after applying it.
- `cashel_toon-looks__take_off_look` removes the pack's effects and
  restores the saved material settings. A later manual outline edit
  stays in place. Use Undo for the most recent change when the aim is
  to return to the previous preset.

## Example for a busy 3D park

For a request to compare looks, use `price_look` and the popup preview
without changing the game. To try warm colours with fine brown ink and
no second geometry pass for outlines, use this input for `price_look`.
For a requested edit, pass the same input to `apply_look`.

```json
{"preset":"custom","bands":4,"softness":0.3,"shade":"warm","ink":true,"ink_width":1,"ink_colour":"brown","ink_strength":0.6,"steps":true,"levels":6,"extra":"none","outline":false}
```

Capture the same view in sun and in shade. Check the player's silhouette
against trees and check fine details at the camera's normal distance.
For a busy image, reduce `creases` or disable `steps` and compare again.
If the goal includes older browsers, check outlines separately.

- If the colours barely change, check for custom shaders, see-through
  surfaces and imported models. Keep their materials intact.
- If a screen effect is missing, count the existing effects on the
  world and camera. Keep the builder's effects and choose fewer extras.
- If a paint id already belongs to a material, leave it in place.
  Give the affected shape its own standard material if styling it is
  part of the request. Reapply once and check that shape.
- A timeout or the 256-edit limit means there is no measurement.
  Report that limit. Only put a look on the game to measure it if
  the person wants that change.

## Custom settings

The custom values, each held to its range:

| Value | What it does | Range |
| --- | --- | --- |
| `bands` | flat steps of light on a surface | 2 to 6 |
| `softness` | how soft a step's edge is | 0 to 1 |
| `shade` | the shade's colour: `cool`, `warm`, `neutral`, `deep` | |
| `rim`, `shine` | the lit edge and the shine spot | 0 to 1 |
| `ink` | ink lines on, true or false | |
| `ink_width` | line width in pixels | 0.5 to 4 |
| `ink_strength` | how dark the lines are | 0 to 1 |
| `ink_colour` | `black`, `plum`, `brown`, `graphite`, `navy` | |
| `ink_fade` | metres away where the lines fade | 10 to 400 |
| `creases` | how much ink the folds get | 0 to 1 |
| `steps` | colour steps on, true or false | |
| `levels` | brightness steps per colour | 2 to 8 |
| `saturation` | colour richness, 1 as it was | 0.5 to 2 |
| `extra` | `none`, `halftone` dots or `hatching` | |
| `outline` | outlines on, true or false | |
| `outline_width` | outline width in pixels on a 1080p screen | 1 to 10 |

## How to use it well

1. Pick the look from the person's words: anime or cel-shaded is `anime`,
   cartoon or toon is `cartoon`, comic or graphic novel is `comic`,
   storybook, painted or Ghibli-like is `storybook`, sketch or pencil is
   `sketch`, claymation or soft is `clay`. When they describe a mix, start
   from the nearest look's values and change only what they asked for,
   as `custom`.
2. Before applying a look to a big world, price it. The ink lines and
   colour steps are each one pass over the screen. The outlines draw every object a second time,
   which costs most in a busy scene. If the frame is over budget, turn
   `outline` off first: the ink lines already trace every model.
3. Apply the requested look and check it in the game's own lighting. A
   clear sun brings out the bands. Soft sky light alone shows fewer.
4. Make the game's own new materials as usual after the look is on, then
   press the look again so they turn toon too.

The person can do all of this from the plugin's popup: its **Looks**
page has the six look cards and Take the look off, and **Make your own**
puts the settings beside a live before-and-after preview, with Apply my
settings and What does it cost?. The popup's values are what `custom` uses;
read them with `read_plugin_panels`.

A 2D game is refused: its look comes from its own pictures and palette.

On an old browser with only WebGL2, the toon materials, outlines, colour
steps, dots and hatching still draw, but the ink lines don't: they read
the frame's depth and surface directions, which that browser's simple
look doesn't give, and the frame report says so. Keep `outline` on for a
game that must look inked there too.

Toon Looks remembers what each material was so it can take the look off
again. It remembers up to a few hundred materials; past that it leaves
the rest as they are and says how many.

If a shader name is in use, preserve the existing file. This can happen
with hand edits or an older custom look. Explain which shader is involved
and ask before moving it or updating references. Never delete it to retry.
