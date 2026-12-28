---
name: parkour
description: Give 3D characters parkour with the Parkour plugin, tune each move, and check where a player can go. Use whenever the person asks for sliding, vaulting, mantling, climbing over things, wall running, wall jumps, ziplines, grappling hooks, rope swings, rail grinding, dodge rolls, dashes, free running or fast movement, asks whether a player can reach or jump to a place, or wants a level built for a character that moves like that.
---

# Parkour

Parkour gives a 3D character eight ways to move on top of its walk: slide,
vault, wall run and climb, zipline, grapple, rail grind, roll and dash. It
needs a character that walks with `character.move` and is not flat.

- **`cashel.parkour.runner`** goes on the character and moves it.
- **`cashel.parkour.looks`** goes beside it: a pose for each move on any
  skeleton, the rope, dust, sparks, streaks and sounds.
- **`cashel.parkour.line`** makes an object a zipline or a rail.
- **`cashel.parkour.hook`** makes an object a grapple point.
- **`cashel.parkour.surface`** rules moves out for one wall or floor.

Everything it does scales with the character's height and running speed, so
make those right first. Don't write moves of your own in scripts for what the
plugin does: tune it, or build on its events.

## Check the game first

Run `list_parkour`. It says who has parkour, what each move is worth in
metres for that character, and every line and grapple point in the game. For a
question alone, answer from it and change nothing.

`give_parkour` puts the behaviours in the game by itself, so there is no need
to take the plugin's parts first.

### A rooftop chase

Suppose `hero` walks and the person asked for a fast rooftop run. Check the
real ids and positions first.

1. Give it the moves:

   ```json
   {"object":"hero","style":"arcade"}
   ```

2. Read the answer for its keys and run `list_parkour` for its numbers: how
   high it vaults, how far it jumps at a run, how far its rope reaches.
3. Build the roofs from those numbers with your ordinary tools.
4. Run `map_moves`. It lists every place it can't reach, by how much, and the
   `make_way` call that fixes each. Either move the roofs or make the way:

   ```json
   {"from":[0,0,4],"to":[0,9,-14],"with":"zipline"}
   ```

5. Run `map_moves` again, then playtest the route.

## The tools

- **`give_parkour`**: gives one character the moves in one change that Undo
  takes back: the runner, the looks, keys nothing else uses for the grapple
  and the dash, dust and sparks, and a follow camera that widens with speed.
  - `style`: `arcade` is quick and generous, `realistic` is heavier with no
    rope, rails or dash, `cartoon` is fast and bouncy.
  - `without`: moves to leave out, such as `["grapple","dash"]`.
  - `controls`, `camera`, `effects`: false leaves that part out.
  - Above 120 steps a second it also raises the World's `call_share`, so a
    move is never cut off online. Raised `tick_rate` afterwards? Run it again.
  - Running it again on the same character changes its style and keeps what it
    was tuned to.
- **`list_parkour`**: described above. It changes nothing.
- **`tune_moves`**: `on` and `off` for moves, `settings` for any number by
  name, `reset` to go back to the style's own.
- **`map_moves`**: every place a character can get to from where it starts
  (or from `start`, an object such as a checkpoint), the move that gets it
  there, and the misses. `at` and `wide` map a smaller part in more detail.
- **`make_way`**: puts in the step, ledge, zipline, rail or grapple point that
  joins two places. `best` picks one the character can use.
- **`practice_course`**: one place for each move, sized by the character's
  own numbers. It is one object: delete it when done.
- **`show_move`**: a copy of the character that does one `move` over and over,
  with the wall, block, line or ledge it needs, as far as its numbers take it.
  Use it to look at one move after tuning it, or keep it as a trainer that
  shows a player the way. `at` and `facing` place it. It is one object and one
  character: delete both when done.
- **`add_line`**: a zipline or a rail between two points or along a `path`, or
  of an `object` the game has (a cable, a pipe, a kerb). It runs along the
  object's longest side, and the answer says how long that is.
- **`add_point`**: grapple points `at` places or on `objects`.

`show_reach`, and inputs named `who`, `pick`, `show`, `miss` and `pointer`,
are for the plugin's own window. Leave them out.

## Choosing numbers

`docs/tuning.md` in the plugin lists every number in each style. These change
the feel most:

| To make it | Set |
| --- | --- |
| Slide further | `slide_grip` lower, `slide_boost` higher |
| Climb higher things | `vault_height`, `wall_climb` |
| Vault only when asked | `vault_when` to `jump` |
| Stay on walls longer | `wall_time` |
| Swing instead of being pulled | `grapple_way` to `swing` |
| Grapple only marked places | `grapple_to` to `points` |
| Slide on a key of its own | `slide_key` to that control's name |
| Keep its speed after a move | `carry_loss` lower |
| Reward stringing moves together | `flow_speed` higher |

```json
{"object":"hero","settings":{"wall_time":2,"grapple_way":"swing"},"off":["dash"]}
```

After a change to `vault_height`, `wall_climb`, a jump or a running speed,
run `map_moves` again: a place that was safely out of reach may not be now.

## Building a level for it

- Give each move a landing long enough to see the next one from.
- Leave a run-up before a gap: a jump at a walk goes much less far.
- Put grapple points 4 to 8 m above the way a player should go, and beyond
  the gap rather than over the edge.
- A zipline goes down from its start, or a rider crawls.
- Walls for running along are plain, tall and longer than one run.
- A car, a boat or anything else a player gets into has the Parkour surface
  behaviour with `vault` set to `jump`, or running up to it to get in vaults
  onto its roof. `give_parkour` sets it on those the game has with a driver's
  seat. Set it yourself on one you add later.
- To keep a player out of somewhere, use `map_moves` to prove it, then the
  Parkour surface behaviour on the wall they would use.

## Hearing the moves

Scripts on the character get an event as each move begins: `parkour_slide`,
`parkour_vault`, `parkour_perfect_vault`, `parkour_wall_run`,
`parkour_wall_climb`, `parkour_wall_jump`, `parkour_zipline`, `parkour_rail`,
`parkour_line_jump`, `parkour_grapple`, `parkour_roll`, `parkour_dash`,
`parkour_air_jump`, `parkour_slide_jump`, `parkour_chain` and
`parkour_ended`. `game.event_data()` has the number that matters.

```lua
function on_event(self, name)
  if name == "parkour_chain" then
    game.log(`{game.event_data().count} moves in one go`)
  end
end
```

A script can also ask. An enemy, a cutscene or a power-up uses the contract:

```lua
local parkour = require(game.ReplicatedStorage["contract-parkour-1"])

function on_event(self, name)
  if name == "shot_at" and parkour.doing(self) == "none" then
    parkour.ask(self, "slide")
  elseif name == "cutscene" then
    parkour.hold(self, true)
  end
end
```

`docs/for-scripts.md` lists every event and function. Never write
`parkour.*` state from a script: the plugin writes it each step.

## With the character's own clips

The poses go on top of whatever plays. For a model with clips for a move, name
them on the looks behaviour, and that move is not posed:

```text
slide=Slide_Loop, vault=Vault, roll=Roll
```

Name only clips the model has.

The looks also pose its jumps: a leap, a kick off a wall, a landing that bends
its knees. `leaps` false leaves the model's own jump clip alone. `flips` is how
often it turns over in the air off a wall, a line or a rope, when there is
height for it: `never` (the realistic style's own), `sometimes` or `always`.
Set `never` for someone in armour or a big animal on two legs.

## Proving it

1. `playtest_game` with the keys held at the right seconds, such as `forward`
   and `run` throughout and `crouch` for the slide. A move that never comes
   usually means it was walking rather than running, or that the thing in its
   way is over `vault_height`: `list_parkour` says both.
2. `take_game_screenshot` during a slide, a vault and a ride, from the
   player's own camera.
3. If a move fires where it shouldn't, such as a vault over a shop counter,
   rule it out there with the Parkour surface behaviour instead of turning the
   move off everywhere.
