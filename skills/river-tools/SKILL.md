---
name: river-tools
description: Carve a river with shores into a game's terrain, check it runs downhill, give it foam and make floating things drift on it. Use when the person asks for a river, stream, creek, brook, canal or rapids, or when a world you build needs one.
---

# River Tools

River Tools carves a river into a terrain (a 3D `plane` object) in one
change, which the person can take back with one Undo. It works on any
terrain, at any size and in any art style: the river's look comes from the
game's own water settings and the shore's ground.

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
   or a boat left alone does. Its `every` setting is a `/tune` knob: 2 or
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

## Good rivers

- Start high and end low, at the terrain's edge, a lake or the sea.
- A river widens towards its mouth. Bends look more natural than straight
  lines, so give it 6 to 20 points.
- A shallow, fast river has more foam. A wide, slow one is calm.
- Match the shore to the style: `Sand` or `Mud` for a calm river, `Rock`
  for a mountain stream, `Grass` where the land is green to the water, and
  `none` for a canal with hard edges.
