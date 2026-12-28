# Camera Kit (`cashel.camera-kit`)

A launch Marketplace plugin. It gives any Cashel game, 2D or 3D, camera
shots. A shot can follow a player, frame a group, ride a rail, show a room
or play a cutscene. One director on the game's camera shows the live shot
with the highest priority and blends between shots with eases.

## What is in the folder

| Path | What it is |
| --- | --- |
| `cashel-plugin.json` | The manifest: two game parts, three tools and the popup |
| `game/shot.json`, `game/shot.luau` | The `shot` behaviour: one way of seeing the game. It has settings, and `camera_shot` state with `on` and `boost` |
| `game/director.json`, `game/director.luau` | The `director` behaviour: picks the live shot for each player, blends and hands back |
| `studio/add_shot.luau` | `add_camera_shot`: one shot from a preset, plus the director when the game has none |
| `studio/list_shots.luau` | `list_camera_shots`: every shot, highest priority first |
| `studio/check.luau` | `check_cameras`: what would keep a shot from showing, each with its fix |
| `studio/shared.luau` | What the three tools share: reading shots, objects and the game's files |
| `studio/popup.json` | The popup, drawn with the Studio's Astryx parts: Add a shot, Shots and Check pages in a sidebar |
| `skills/camera-kit/SKILL.md` | The assistant's skill |
| `tests/*.json` | The plugin's own tests (`cashel-studio plugin test`) |
| `NOTICE-cashel.camera-kit.txt` | Credits |

All the code is boxed Luau. The game parts run in the game's script sandbox.
The Studio tools reach the game only through the Studio's own calls
(`query_game`, `read_game_json`, `read_game_file`, `apply_game_edits` and the panel store).

## Where its design comes from

The design learns from Phantom Camera (a Godot add-on, MIT licensed,
Copyright (c) 2022 Marcus Skov) and from the public documents of Unity's
Cinemachine. Both use virtual cameras with a priority, one host that shows
the highest, follow and framing modes, and blends that start from a
snapshot of where the camera was. No code was copied from either: the kit
is written from scratch in Luau. Unreal's camera modifiers and view-target
blends follow the same idea.

One difference from Cinemachine: during a blend, Cinemachine keeps
updating the outgoing camera, so a blend between two moving shots mixes two
moving views. The kit blends from a snapshot of where the camera was when
the new shot took over (as Phantom Camera and Unreal's view-target blend
do), which is cheaper and plays the same after a rollback. For the short
blends games use the difference is small.

## Limits today

- Online, each player with a view of their own adds to the director's
  script work. Up to four fit in one tick's budget; five or more fault.
  Shared shots and `group` shots cost the same for any number of players.
- In 2D a shot's `player` setting is ignored: the 2D game has one camera.
- In 2D, when no shot is live the camera object stays where it was.
- On hand-back the field of view goes back to what the game had when the
  first shot took over. A game script that changes the field of view while
  a shot shows should set it again after the hand-back.

## Tests

Run `cashel-studio plugin test` on this folder to check input errors and
the messages shown before a game has taken the parts. In a game that
has both behaviours, try a base shot, walk into and out of a room,
then replay the route to check the transitions.
