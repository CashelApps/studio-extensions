# For scripts

A game's own scripts, and other plugins, can hear every move and make a
character do one.

## Hear a move

Each move raises an event on the character as it begins. Its data has the
number that matters.

```lua
function on_event(self, name)
  if name == "parkour_vault" then
    game.log(`Over something {game.event_data().height} m high`)
  elseif name == "parkour_chain" then
    local score = game.event_data().count * 100
    game.log(`A chain worth {score}`)
  end
end
```

| Event | When | Its data |
| --- | --- | --- |
| `parkour_slide` | A character began to slide. | `speed`: how fast, in metres a second |
| `parkour_slide_jump` | It jumped out of a slide. | `speed`: how fast it goes on, in metres a second |
| `parkour_vault` | It began to go over or up onto something. | `height`: how high that is above its feet, in metres |
| `parkour_perfect_vault` | It pressed jump just as the vault began, and won speed. | `speed`: how fast it leaves |
| `parkour_wall_run` | It began to run along a wall. | `side`: -1 for a wall on its left, 1 on its right |
| `parkour_wall_climb` | It began to run up a wall. | `height`: how far up it will get, in metres |
| `parkour_wall_jump` | It jumped off a wall. | `push`: how hard it pushed off |
| `parkour_zipline` | It took hold of a zipline. | `line`: the line |
| `parkour_rail` | It landed on a rail. | `speed`: how fast, in metres a second |
| `parkour_line_jump` | It jumped off a zipline or a rail. | `speed`: how fast it goes on, in metres a second |
| `parkour_grapple` | Its rope took hold. | `length`: how long the rope is, in metres |
| `parkour_roll` | It rolled out of a fall. | `fell`: how far it fell, in metres |
| `parkour_dash` | It dashed. | `speed`: how fast, in metres a second |
| `parkour_air_jump` | It jumped again in the air, with a move's speed kept. | `up`: how fast it went up |
| `parkour_chain` | A chain of moves is over: it has walked for a while since the last. | `count`: how many it strung together |
| `parkour_ended` | A move ended. | `move`: which, such as wall_run |

## Make a character do a move

```lua
local parkour = require(game.ReplicatedStorage["contract-parkour-1"])

function on_tick(self, dt)
  -- An enemy that slides when it is shot at.
  if game.get(self, "enemy.under_fire") and parkour.doing(self) == "none" then
    parkour.ask(self, "slide")
  end
end
```

| Function | What it does |
| --- | --- |
| `ask(character, what)` | Has a character do a move on its next step. Answers whether it is one that can. |
| `hold(character, held)` | Keeps a character from any parkour, as in a cutscene or a glide of the game's own, or lets it again. Its jumps are not posed while it is held, so its own clips show. |
| `drive(character, driven)` | Has a character nobody plays move as one with a player would: it looks round as often, and pushes the way it faces, so it climbs a wall that stops it. For a rival, a partner or a trainer. A crowd costs less without. |
| `doing(character)` | The move a character is in, carry while it keeps the speed one won, or none. |
| `flow(character)` | How much flow it has built by stringing moves together, 0 to 1. |
| `aimed(character)` | What its rope would take hold of now, or nothing. |
| `number(character, name)` | One of its numbers in metres and seconds, as its steps use it. |

A character no player drives goes on the way it is walking. It vaults what
it meets and rolls out of falls by itself. It slides, jumps, dashes and
throws its rope when a script asks.

## Have it do one move over and over

The **Parkour practice** behaviour goes on a character nobody plays, beside its
Parkour. It runs from where it was put, does one move, and starts again. The
Studio's `show_move` tool sets one up with the wall, block or line it needs.
Use it for a trainer at the start of a level, or on a menu's screen.

## Read what it is doing

A screen, an animation graph or a script in another language can read the
character's state instead:

| State | What it is |
| --- | --- |
| `parkour.doing` | 0 none, 1 carrying speed, 2 slide, 3 vault, 4 wall run, 5 wall climb, 6 zipline, 7 grapple, 8 rail, 9 roll, 10 dash |
| `parkour.speed` | How fast its move goes, in metres a second. On a swinging rope, how long the rope is, in metres |
| `parkour.flow` | 0 to 1 |
| `parkour.chain` | How many different moves it has strung together |

Only read these. The plugin writes them each step.

## Move it somewhere else

Put the character where you want it, as you would without parkour: a door, a
lift, a trap, a new life. If it was on a rope, a line, a wall or in a vault,
it lets go and walks or falls from where it is now.

## Rule a move out

The **Parkour surface** behaviour turns moves off for one wall or floor. For
a whole scene, use `parkour.hold(character, true)` and let it go again with
`false`: a cutscene, a shop, a seat.
