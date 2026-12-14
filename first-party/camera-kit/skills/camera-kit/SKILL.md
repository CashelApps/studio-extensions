---
name: camera-kit
description: Set up and switch the game's camera with the Camera Kit plugin's shots, in 2D or 3D. Use whenever the person asks for a camera that follows the player, a side-scroller, top-down, isometric, over-the-shoulder or group camera, a camera that changes per room or zone, a camera on a rail or dolly, a cutscene camera, smooth blends between camera views, or asks why their camera shots don't show.
---

# Camera Kit

The Camera Kit gives a game **camera shots**. Each shot is an ordinary
object carrying the kit's `shot` behaviour (`cashel.camera_kit.shot`). It
says where the camera sits, what it follows and looks at, its priority and
how it blends in. One **director** (`cashel.camera_kit.director`) on the
game's camera object shows the live shot with the highest priority, and it
blends over to it with that shot's ease. When no shot is live, it hands the
camera back to the game's own. The game's code never moves the camera
itself: it turns shots on and off.

It works in 2D and 3D, for one player and for several. Every pick is made in
the game's step and kept in its state, so rollback, saved games and late
joiners all see the same camera.

## Check the game first

Start with `list_camera_shots`. If a game already has the right shot, adjust
that shot instead of adding a duplicate. The tools explain when the two
behaviours are missing. For a requested edit, use `take_plugin_parts` with
plugin `cashel.camera-kit` if needed. For a question or diagnosis alone,
report what's missing and leave the game untouched.

### A follow camera and a shop interior

Suppose the game has a player object `hero` and a marker `shop-centre` at
the centre of the shop. Check the actual ids, position and room dimensions
first. Run `add_camera_shot` once for each shot you need.

```json
{"kind":"follow","targets":"hero","id":"hero-view","priority":10,"lag":0.2,"blend":0.4}
```

```json
{"kind":"room","targets":"hero","zone":"shop-centre","zone_size":[12,6,9],"id":"shop-view","priority":20,"blend":0.6}
```

Walk from the street into the shop, stop, then walk out again. The fixed
view should win inside the box and hand back to the follow shot outside.
If the view flickers at the door, check the zone centre and size against the
player's route. If it never switches, check for a missing target, a shot
turned off, a higher active priority or a boost left over from a cutscene.

## The tools

- **`add_camera_shot`**: adds one shot from a preset as one change that
  Undo takes back. It also puts the director on the game's camera object
  when the game has none, and makes a camera object if there isn't one.
  Its input:
  - `kind`: one of the kinds below (default `follow`).
  - `targets`: the ids of what the shot follows, with spaces between. Leave
    it out to follow the chosen object, or the game's players when nothing
    is chosen (`group` takes every player). It stops when an id isn't in
    the game.
  - `zone`, `zone_size`: for `room`, the room's object, and the box round it
    in metres.
  - `rail`: for `rail`, two or more object ids in order. Leave it out and
    it lays two posts, `<shot>-start` and `<shot>-end`, beside the targets.
    Move them to lay the path. For a path made from existing posts, use
    `{"kind":"rail","targets":"hero","rail":"entry bend exit"}` with the
    game's real post ids. A single post or one repeated id cannot form a
    rail. For a loop, name the starting post again at the end.
  - `priority`, `blend` (seconds, 0 cuts), `ease` and `lag` (seconds, 0
    sticks) change those numbers. Leave any of them out and the kind keeps
    its own. (`custom: false` is the popup's "Set it myself" switched off:
    it ignores the four. Leave `custom` out.)
  - `player`: 1 to 8 shows the shot only to that player (split screen,
    online). 0, the default, shows it to every player. In 2D there is one
    camera, so `player` is ignored there.
  - `id`, `name`: the new object's own id and name.
- **`list_camera_shots`**: every shot, highest priority first, and where the
  director rides. It changes nothing.
- **`check_cameras`**: says what would keep a shot from showing as meant,
  each with its fix. It changes nothing. Run it after setting cameras up,
  and whenever the person says a camera doesn't show. Its rules:
  - `parts_not_taken`: the game doesn't hold the kit's behaviours yet
  - `unread`: a shot's object couldn't be read from its file
  - `no_director`, `many_directors`
  - in 2D, `director_not_on_camera` and `two_movers`
  - `no_targets`, `missing_target`, `short_rail`, `missing_zone`
  - `group_distance`, `limit_box`
  - `tie` compares the starting priority plus boost of shots without zones.
    All 2D shots share a view, even when their player settings differ.

The person meets the same tools in the kit's popup, opened from the Plugins
button, which has three pages: **Add a shot** with a list of the kinds,
**Shots**, a table of every shot with its count in the sidebar, and
**Check**, whose banner says whether the cameras look right and whose table
gives each problem's fix. "Follow with a camera shot" is also on each
object in the Objects tab.

## The kinds

| kind | where it sits | good for |
| --- | --- | --- |
| `follow` | behind and above, catching up smoothly | most 3D games, platformers |
| `behind` | over the shoulder, turning as the target turns | third-person action, driving |
| `side_scroller` | from the side, waiting until the target leaves a dead zone, looking ahead | 2D and 2.5D platformers, runners |
| `top_down` | high above, looking down | twin-stick, top-down RPGs, 2D top-down |
| `isometric` | a narrow lens from a corner | tactics, city builders, ARPGs |
| `group` | backs off to keep every target in view | local co-op, party games, fighting games |
| `rail` | rides a path of posts nearest the targets | corridors, races, dolly shots |
| `room` | fixed, shown while a target is inside the room's box (priority 20) | Resident Evil-style rooms, shops, arenas |
| `cutscene` | fixed, starts off (priority 100) | intros, reveals, boss entrances |

Start with one base shot: `follow`, `side_scroller`, `top_down` or
`isometric`. Add `room` shots over it for the places that need their own
view. Then add `cutscene` shots for the moments the game turns on.

## Switching shots from the game

A shot's settings are ordinary behaviour settings: change any of them with
`set_setting` on the shot's object, behaviour `shot`. A running game
switches shots by their `camera_shot` state, or by an event, from any
script, trigger, button or screen:

Use the id returned by the add tool. Call this from the start and end of
the moment, including a skip or cancellation.

```lua
local function show_reveal(on)
  local shot = game.find("camera-shot-cutscene")
  if shot then
    game.set(shot, "camera_shot.on", on)
    game.set(shot, "camera_shot.boost", if on then 100 else 0)
  end
end
```

The shot also accepts `camera_on`, `camera_off` and `camera_toggle`
events. Use a single way to switch it at each transition.

A boost adds to the priority. Set it back to 0 to return to the others. A
tie keeps the shot already showing, so give always-live shots different
priorities.

## Several players

A shot shared by every player (`player` 0) that follows several targets
owned by different players, such as a `follow` shot on the players' heroes,
follows each player's own hero on that player's screen. To frame them all
together on one screen, use a `group` shot. A shot with `player` set shows
only on that player's screen, and when it goes that player's camera goes
back to the shared one.

Online, the director's work grows with each player that has a view of its
own. About four such players fit in one tick's script budget today; a game
with more should keep to shared shots (one view for everyone) or `group`
shots.

## Settings worth knowing

- `follow`: `stay`, `follow`, `framed`, `group` or `rail`.
- `look`: `targets`, `own` (the way the shot object faces) or `mimic` (the
  way the first target faces).
- `offset`, `offset_turns`, `look_offset`, `lag`, `turn_lag` and `lead`
  (seconds of look-ahead).
- `dead_zone`, for `framed`.
- `padding`, `min_distance` and `max_distance`, for `group`.
- `field_of_view`, in degrees. 0 keeps the game's own.
- `limit` with `limit_min` and `limit_max`: keeps the camera inside a box,
  such as the level's edges.
- `zone` and `zone_size`.
- `blend` and `ease`: `ease_in_out`, `linear`, `ease_in`, `ease_out`,
  `overshoot` or `cut`.
- On the director: `back_blend` and `back_ease`, for going back to the
  game's own camera.

## 2D

In 2D the director moves its own object. That object must be the game's
camera object (`camera = true`), and nothing else may move it. Leave the
built-in 2D `camera` behaviour off that object. The add tool and the check
both say so when it is there. In 2D only where a shot sits counts. Its
`offset` x and y are in the game's units, and `view_height` on the camera
object still sets the zoom. When no shot is live in 2D, the camera object
stays where the last shot left it, since the 2D game has no other camera to
go back to.

## Proving it

After adding shots, run `check_cameras`, then a playtest whose route walks
the player through each room's zone. A `shows` check confirms what is in
player 1's camera there.
