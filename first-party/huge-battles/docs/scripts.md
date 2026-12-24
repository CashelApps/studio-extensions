# Scripts and other plugins

Scripts lead armies, hurt regiments and hear what happens through the
battle's `field` module:

```luau
local Field = require(game.ReplicatedStorage["cashel-huge_battles-field"])

-- Send the riders at a regiment, and form the foot into a square.
Field.order(workspace.blue_riders, "charge", { target = workspace.red_archers })
Field.order(workspace.blue_swords, "march", { x = 20, z = -35, run = true })
Field.form(workspace.blue_spears, "square")

-- A spell that fells about 25 soldiers and frightens the rest.
Field.strike(x, z, 12, 25, 30, 1)
```

| Call | What it does |
| --- | --- |
| `Field.order(regiment, order, said)` | Gives an order: `hold`, `march`, `attack`, `charge` or `withdraw`. `said` has `x` and `z`, or `target`, and may have `run`. Answers whether it was heard: a regiment on the run hears nothing. |
| `Field.form(regiment, name)` | Changes its formation. `next` takes the one after. |
| `Field.strike(x, z, reach, soldiers, shock, army)` | Fells soldiers near a place and frightens the rest. `army` spares its own side. Answers how many fell. |
| `Field.near(x, z, reach, army)` | The regiments near a place, the nearest first. `army` leaves out its own side. |
| `Field.all()` | Every regiment on the field, with its place, army, mode and strength. |
| `Field.begin()` | Starts a battle that waits. |
| `Field.set_pace(percent)` | How fast it runs. 0 stops it, and orders still go through. |

A regiment's shared state can be read and shown anywhere. `regiment.men`
holds two numbers, the soldiers left and how many it began with, and
`regiment.heart` holds its nerve and its tiredness, each out of 100:
`local left, began = game.get(regiment, "regiment.men")`. A screen reads the
first as `regiment.men[0]`. `battle.winner` is the side that won, and
`battle.phase` is 2 once the battle is over.

## Events

Any script or plugin can listen for what happens in the battle. Most
events carry the regiment, its army, a count and where it happened.

| Event | When |
| --- | --- |
| `battle_began` | The fight starts. |
| `battle_charge` | A charge goes home. `count` is how hard, 100 for a usual one. |
| `battle_broke` | A regiment loses its nerve and runs. |
| `battle_rallied` | One that ran forms up again. |
| `battle_destroyed` | The last of a regiment falls. |
| `battle_general_fell` | An army's general falls. |
| `battle_arrived` | A regiment that was on its way comes to the field. |
| `battle_in_place` | A regiment on the march reaches the place it was sent to. |
| `battle_left` | A regiment runs off the field for good. |
| `battle_hero_blow` | A hero's blow lands. `count` is how many it felled. |
| `battle_over` | One side has won. |

Use them for horns, dust, a camera shake or a line in the story. What each
carries is in the reference.
