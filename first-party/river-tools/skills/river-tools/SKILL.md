---
name: river-tools
description: Carve a river with shores into a game's terrain, or lay one in a 2D game's tile map, check it runs as it should, give it foam and make floating things drift on it. Use when the person asks for a river, stream, creek, brook, canal or rapids, or when a world you build needs one.
---

# River Tools

River Tools carves a river into a terrain (a 3D `plane` object) in one
change, which the person can take back with one Undo. It works on any
terrain, at any size and in any art style: the river's look comes from the
game's own water settings and the shore's ground.

In a 2D game the same tools work on a tile map. Read
[In a 2D or tile game](#in-a-2d-or-tile-game) below; the rest of this page
is for a terrain.

## The tools

- `cashel_river-tools__carve_river`: carves the bed along `path`, fills it
  with water that flows from the first point to the last, shapes the shores
  and sets how fast the water runs.
  - `terrain`: the terrain's object id. Leave it out when the game has only
    one terrain.
  - `path`: `[x, z]` points in metres from the terrain's middle, from the
    spring to the mouth, 2 to 64 of them. Leave it out and the tool finds a
    way down for itself, from the highest ground inside the terrain to the
    lowest edge.
  - `river`: 1, 2 or 3 carves the river of that number from
    `find_rivers`, in place of `path`.
  - `width` and `mouth_width`: metres across at the spring and at the
    mouth. The mouth is twice the spring unless you set it.
  - `depth`: metres from the bank to the bed (1.5 unless set).
  - `banks`: how steep the banks are, in degrees.
  - `follow_valleys`: true lets the river bend into the low ground near the
    path, so it looks like water found its own way.
  - `flow_speed`: how fast the water looks to run, in metres a second.
  - `shore`: `Sand`, `Mud`, `Ground`, `Rock`, `Grass`, `Snow` or `none`,
    and `shore_width` in metres.
  - `foam`: true takes the plugin's foam shader and puts it on the water
    in the same change, so it whitens where it is fast or shallow.
  - `pointer`: a stroke the person drew with the River brush in the game
    window, `{ "strokes": [ { "points": [[x, y, z], ...] } ] }` in world
    metres. Give it instead of `path` to carve the same river they drew,
    as one change.
- `cashel_river-tools__check_river`: reads the ground along a path, or
  along the last river carved, and says where it would run uphill or falls
  steeply. It changes nothing. With `profile` true it also answers the
  ground's height along the river, as `[metres along, height]` points.

- `cashel_river-tools__find_rivers`: finds up to three rivers the land's
  own rain would make, the biggest first, each with its `path`, `length`,
  `drop` and `drains`, the share of the land's rain it carries. It changes
  nothing, and finds none on flat ground.

After each change you make to the game, the plugin checks by itself that
the river carved last still runs. A `river_runs_uphill` finding says where
its bed now climbs. Give a road there a culvert or a bridge, or take back
what raised the ground.

The popup's Shape the bed page lets the person drag the river's width,
depth and banks. What it shows, and the numbers they set, are in
`read_plugin_panels`'s answer for the panel `shape`.

## How to use it

Ask for the intended terrain if you cannot identify it. A check reads
the ground. A carve edits it and changes the terrain's water settings,
which can affect existing water on that terrain. Only carve when the
person wants an edit. Preview before cutting through an existing road,
bridge or building.

1. Read the terrain's size first (`read_game` on the terrain) so the path
   stays inside it, and look at it from above (`look_at_terrain`) to see
   where the valleys are.
   On land that already has hills and valleys, `find_rivers` gives you
   paths that need no planning: carve one with `river`, and skip step 2.
2. Run `check_river` on the path you plan. Where it says the river runs
   uphill, move the points into lower ground and check again. A check
   samples the supplied line. The final carve may bend away from that
   line when `follow_valleys` is on.
3. Run `carve_river` once with the whole path. Carving again carves a
   second river, so change a river by taking the change back with Undo and
   carving it again.
4. Look at it from above, and play the game to see the water move.
5. For things that float on the river (leaves, logs, boats, ducks), take
   the plugin's parts into the game with `take_plugin_parts` and attach its
   `drifts` behaviour (`cashel.river_tools.drifts`) to each one. The
   engine's floating already carries anything with a `density` below the
   water's down the current; `drifts` turns it to face downstream, as a log
   or a boat left alone does. In a 2D game use `floats_along` instead. Its `every` setting is a `/tune` knob: 2 or
   4 save script time on a river full of floating things.

How much of the water turns white is a knob too. `tune_game_settings`
with `cashel.river-tools/foam_amount` draws the river with each amount and
says what it costs. 1 is full rapids, 0.5 a gentler river, and 0 leaves
only the streaks.

## Example for a 200 m square terrain

For a plane named `land`, both coordinates run from −100 to 100. They are
relative to the plane's centre, along its own axes. Use the actual terrain
id and dimensions. First pass the route to `check_river`.

```json
{"terrain":"land","path":[[-80,-20],[0,10],[80,30]]}
```

If it fits the terrain and the intended change, call `carve_river` once.
This keeps the chosen route and leaves room for a wider mouth.

```json
{"terrain":"land","path":[[-80,-20],[0,10],[80,30]],"width":6,"mouth_width":10,"depth":1.5,"flow_speed":1.2,"shore":"Sand","shore_width":4,"follow_valleys":false,"foam":true}
```

- If a sample is off the terrain, move the line inward. Check again
  before trusting the slope. A flat path can pass without a drop.
- If the bed did not change, check the selected plane and use two or more
  distinct points. Automatic routing samples a grid and cannot guarantee a
  continuous downhill path. Inspect the result before keeping it.
- If foam is missing in the stage preview, the preview can only use a
  shader already in the game. Check the finished tool's `foam` result
  before carving again. A second carve adds another river.
- If a floating object's heading stays fixed, check that the object is
  on the water, the flow speed is at least 0.05 m/s and `turn` is positive.

## In a 2D or tile game

`carve_river` lays the game's own water tiles along `path`, its shore tiles
beside them, and a current that follows the bends. It is one change.

- `terrain`: the tile map's object id. Leave it out when the river's line
  lies on only one. Give it when the game has tile maps in more than one
  scene, or the river stops and asks for it.
- `path`: `[x, y]` places in the game, y up, from the spring to the mouth.
  There is no high ground to find a way down from, so always give one.
- `water_tile`: the water's tile, by its number in the tile set or the
  character the map paints it with. Leave it out when the map has `water`
  with one tile for it, or once a river has been laid there.
  `water_fit` is `one` for the same tile everywhere, `sides` for 16 tiles
  that join up or `blob` for 47, counted on from `water_tile`; list them in
  `water_tiles` when they don't follow on.
- `shore_tile`, `shore_fit`, `shore_tiles`, `shore_width`: the same for the
  shore. With no shore tile there is none.
- `width`, `mouth_width`, `depth`, `flow_speed`: in the map's tiles, and
  tiles a second. `width` is for a game seen from above, `depth` for one
  seen from the side, where `path` is the water's surface.
- `seen_from`: `above` or `side`, when it can't be told from how the
  characters move.
- `clear`: true rubs out other tile maps' tiles over the river, such as a
  tree in its way. Only when the person wants them gone.

On its own map the river takes the place of whatever is under it, a wall or
a path too, and leaves water that is already there. Plan the path round
what must stay, or put that on a tile map above the river.

Look at the tile set first and use its real water tiles. If the game has
none, make them for its style, in the game's own tile set, before you lay
the river: River Tools brings no tiles.

```json
{"path":[[-4,7],[-2,2],[3,-1],[5,-7]],"width":3,"water_tile":"12","water_fit":"sides","shore_tile":"28"}
```

Solid ground seen from the side is dug out, and the water goes on a tile
map of its own named in the answer as `map`. The answer's `over` lists what
still lies over the river, and `unread` the turned maps and those with
caves of their own that it can't look over: look at a picture there. Solid
ground with `caves` can't be dug. `check_river` says where the river is dry,
blocked, hidden, off the map or spilling. After your changes the plugin
checks by itself, and a `river_runs_dry` finding names a stretch of more
than four tiles with no water: put a bridge on a tile map above the water
in place of painting over it.

The current is the map's `flow_path`, and what swims is carried along it.
For leaves, logs and empty boats, take the plugin's parts into the game and
attach `floats_along` (`cashel.river_tools.floats_along`). Set `points` to
the way the picture's front is drawn, so it turns downstream; keep it
`keep` from the side, and turn `surface` on there. `again` sends it back to
where it began. Scripts read the current with
`local surface, across, up = game.water_at(x, y, 0)`.

## Good rivers

- Start high and end low, at the terrain's edge, a lake or the sea.
- A river widens towards its mouth. Bends look more natural than straight
  lines, so give it 6 to 20 points.
- A shallow, fast river has more foam. A wide, slow one is calm.
- Match the shore to the style: `Sand` or `Mud` for a calm river, `Rock`
  for a mountain stream, `Grass` where the land is green to the water, and
  `none` for a canal with hard edges.
