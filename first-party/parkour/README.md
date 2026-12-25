# Parkour (`cashel.parkour`)

Gives any 3D character eight ways to move: slide, vault, wall run and climb,
zipline, grapple, rail grind, roll and dash. Each comes in an arcade, a
realistic and a cartoon style and is tuned on a page of its own, where a copy of
the character does it live, over and over, as each number changes. The level
itself is then coloured by everywhere a player can get to, with what is just out
of reach and by how much, and the plugin puts in what is missing.

## What is in the folder

| Path | What it is |
| --- | --- |
| `cashel-plugin.json` | The manifest: the game parts, the tools, the popup's pages and the `parkour` contract |
| `game/moves.luau` | Every rule and number of the moves. It knows of no engine |
| `game/poses.luau` | A pose for each move in a body's own joints. It knows of no engine |
| `game/engine.luau` | Joins the rules to a Cashel character: its controls, its size, what is round it |
| `game/show.luau` | Puts the poses, rope, dust, sparks, streaks and sounds on a Cashel character |
| `game/contract.luau` | What a game's scripts and other plugins may ask: `ask`, `hold`, `doing`, `flow`, `aimed`, `number` |
| `game/runner.*` | The behaviour that moves a character |
| `game/looks.*` | The behaviour that shows it |
| `game/practice.*` | The behaviour that has a character nobody plays do one move over and over |
| `game/line.*`, `game/hook.*`, `game/surface.*` | The behaviours for ziplines and rails, grapple points, and what a wall or floor allows |
| `studio/give_parkour.luau`, `tune_moves.luau`, `list_parkour.luau` | Give a character the moves, tune them, and say what they are worth |
| `studio/map_moves.luau`, `make_way.luau`, `show_reach.luau` | Map where a character can go, make a way to a place, colour the scene by it |
| `studio/add_line.luau`, `add_point.luau`, `practice_course.luau` | Put in ziplines, rails, grapple points and a course to practise on |
| `studio/show_move.luau`, `sets.luau`, `place.luau` | Put a copy of the character in to do one move, on a set sized by its own numbers, where there is room |
| `studio/trace.luau` | Runs the rules in a small world of boxes, for the sets and the map |
| `studio/reach.luau`, `world.luau`, `build.luau`, `shared.luau` | What the tools share: finding ways, reading the level, building |
| `studio/popup.json` | The popup's pages. `reach.json`, `line.json`, `point.json` and `move_*.json` are its live views of the game |
| `pictures/` | Pictures of each move and style, drawn by the engine |
| `portable/moves.json` | Saved cases of what the rules answer, for a version of them in another language |
| `docs/` | The pages people read, with examples the tests run |
| `skills/parkour/SKILL.md` | The assistant's skill |
| `tests/*.json` | The plugin's own tests (`cashel-studio plugin test`) |
| `NOTICE-cashel.parkour.txt` | Credits |

All the code is boxed Luau. The game parts run in the game's script sandbox,
and the Studio tools reach the game only through the Studio's own calls.

## The rules stand apart

`game/moves.luau` takes a body, what its player wants and a world it can ask
questions of, and answers how the body moves. It has no Cashel call in it, so
the same file runs in the game, in the map, in the sets and in the tests,
and it can be carried to another engine. `portable/moves.json` holds 19 cases
a new version has to answer the same: see `docs/other-engines.md`.

What the map shows is therefore what the game does: both step the same rules
with the same numbers.

## Where its design comes from

The moves are the ones players know from free-running games. How they are
built learns from the public documents of the three big engines. Unreal's
Mover plugin separates a movement mode from the character and from what the
player asked for, which is why the rules here take the three apart. Unity's
Character Controller package answers with a velocity and leaves the body to
the engine, as `Moves.step` does. All three engines have links between places
that computer players jump or climb by, set apart from what the player's own
character can do. Here the map works its links out from the moves themselves,
so changing a number changes the map.

No code, asset or name comes from any of them, or from a product sold for
them.

## Limits today

- 3D only, on characters that walk with `character.move`.
- A rider holds a line from below or stands on it. It does not climb a rope
  hand over hand or hang from a ledge and shuffle along it.
- Wall runs are for walls that stand still or move slowly.
- The map looks at up to 110 m at a time, in cells that grow with the area.
  Map a smaller part to see a narrow ledge.
- The map asks what the rules allow in still scenery. It does not know of
  doors, lifts or things a script moves.
- Up to 14 characters are posed at once, players first.

## Tests

Run `cashel-studio plugin test` on this folder. It runs `tests/*.json` and
every example in `docs/`. The engine's own tests play the moves in a real
game and hold the rules to `portable/moves.json`.
