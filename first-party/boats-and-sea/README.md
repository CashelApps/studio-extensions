# Boats and Sea

Boats you can sail, motor, hole and sink on any water in a 3D game, and
the Dockyard, a screen to design and test them in. [Its docs](docs/index.md)
say how to use it. This page is for reading or changing the source.

The plugin needs Studio tools 5, sockets 30 and game script API 252.

## What is in it

The rules are plain Luau that touches no game. A thin layer on top writes
and runs them in Cashel, so another engine needs only that layer again.

| Rules, in any engine | What they work out |
| --- | --- |
| `game/hulls.luau` | The kinds of boat, a design in words, and how it floats, leans and moves. |
| `game/sails.luau` | What a sail pulls, how to trim it, and how fast a boat goes at each angle. |
| `game/sea.luau` | The Beaufort scale, gusts and weather plans in words. |
| `game/damage.luau` | Holes, holds, pumps and how long a boat has. |
| `game/course.luau` | Races: laying a course to the wind, laps and places. |
| `game/plan.luau` | Where a boat's parts, seats and weights go. |
| `game/shapes.luau` | The hull, cabin, mast and sail shapes, as points and triangles. |

| The Cashel layer | What it does |
| --- | --- |
| `game/boat.luau`, `hull.luau`, `crew.luau`, `skipper.luau`, `weather.luau`, `race.luau`, `racer.luau`, `buoy.luau`, `to_come.luau` | The behaviours that run those rules as a game plays. |
| `game/aboard.luau`, `dress.luau`, `fleet.luau`, `shaders/` | Reading the engine's boat, and drawing the shapes. |
| `studio/yard.luau`, `pose.luau`, `harbour.luau`, `place.luau` | Writing a boat into a game, its controls and players, and finding open water. |
| `studio/stage.luau`, `float.luau`, `show_boat.luau` | What the Dockyard's live views show, and the marks and words on them. |
| `pictures/` | The boats, weathers and gauges on the pages' cards, all rendered in Cashel. |
| `studio/dock.luau`, `forecast.luau`, `checks.luau`, `shared.luau` | What the Dockyard's pages and tools share. |
| `studio/*.luau` with a `.schema.json` | One tool each, for the person's buttons and the assistant. |

Cashel's own boat physics floats and drives the hull. The plugin adds the
wind in the sails, the water in the holds and everything a player sees.

## The Dockyard's pages

`studio/dockyard.json` and the tools' schemas are written by
`scripts/boats_dockyard/make.py`, so change them there:

```sh
luau first-party/boats-and-sea scripts/boats_dockyard/facts.luau | python3 scripts/boats_dockyard/make.py --facts
python3 scripts/boats_dockyard/make.py
python3 scripts/boats_dockyard/make.py --check
```

The first line is only for a change to the kinds of boat, the ready-made
weathers or the courses. `luau` there is any runner that loads a script
with the plugin's folder as its module root.

## Its tests

`cashel-studio plugin test first-party/boats-and-sea` runs the files in
`tests/` and every example in `docs/`.
