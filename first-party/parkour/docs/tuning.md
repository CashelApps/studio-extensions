# Tuning

Every number of the moves, with what each style sets it to. The first ones
have a slider on their move's page. The rest go in the Parkour behaviour's
**Fine tuning** as `name=value`, with commas between:

```text
slide_top=2.6, vault_keep=0.9, slide_key=roll
```

The assistant sets any of them by name with `tune_moves`, which puts each
where it belongs and says when a name or a value is wrong.

## What they are measured in

- **m**: metres for a person 1.8 m tall. A character half that size gets
  half of each, so a mouse and a giant both move as they should.
- **× run**: shares of the character's own running speed. Make it run
  faster and its slides, rides and dashes are faster too.
- **× jump**: shares of its own jump height.
- **°/s**: degrees a second. **s**: seconds.

## Slide

Crouching while it runs. It goes under what a crouch fits under, speeds up downhill and slows uphill.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| `slide_from` | The slowest it can be going to slide. | × run | 0.7 | 0.7 | 0.7 |
| **`slide_boost`** | The push it starts with. 1 is no push. | times its speed | 1.3 | 1.08 | 1.5 |
| `slide_top` | The most a downhill slide gets to. | × run | 2.2 | 1.6 | 3 |
| **`slide_grip`** | How much it slows each second on the level. | × run each second | 0.45 | 0.8 | 0.25 |
| `slide_slope` | How much a slope speeds it up or slows it. 0 ignores slopes. | share of gravity | 1 | 1 | 1 |
| **`slide_steer`** | How fast the player can turn it. | °/s | 90 | 45 | 140 |
| `slide_jump` | How high it jumps out of one. | × jump | 1 | 0.8 | 1.3 |
| `slide_rest` | How long before the next slide gets its push, once one ends. | s | 0.9 | 1.6 | 0.4 |
| `slide_holds` | `true` ends the slide as crouch is let go. `false` slides from one press until it is slow. |  | true | true | true |

## Vault

Running into something low enough. It goes over what is thin and climbs onto what is deep.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| **`vault_when`** | `running` vaults whatever it runs into. `jump` waits for the jump key. |  | running | running | running |
| `vault_least` | The lowest thing it vaults. Lower is a step. | m | 0.35 | 0.35 | 0.35 |
| **`vault_height`** | The highest thing it goes over. | m | 1.35 | 1.2 | 1.7 |
| **`vault_depth`** | The deepest thing it goes over. Deeper is climbed onto. | m | 1.6 | 1.6 | 2.4 |
| `vault_drop` | The furthest drop behind something it still goes over. | m | 4 | 2.5 | 12 |
| `vault_keep` | How much of its speed it keeps. | share | 1 | 0.85 | 1 |
| `vault_perfect` | The extra for pressing jump just as it begins. 1 is none. | times its speed | 1.2 | 1.05 | 1.4 |

## Wall run and climb

Jumping at the side of a wall runs along it. Jumping straight at one runs up it.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| **`wall_time`** | The longest it runs along one wall. 0 leaves only the climb. | s | 1.5 | 0.7 | 2.6 |
| **`wall_speed`** | How fast it runs along one. | × run | 1.15 | 0.95 | 1.4 |
| `wall_fall` | How far it sinks by the end of its longest run. | m | 0.6 | 0.9 | 0.3 |
| `wall_least` | How far off the ground it must be. | m | 0.5 | 0.5 | 0.5 |
| **`wall_jump`** | How high it jumps off one. | × jump | 1.1 | 0.85 | 1.5 |
| `wall_push` | How hard it pushes off sideways. | × run | 0.8 | 0.6 | 1.1 |
| **`wall_climb`** | How far up a wall its feet get. Its hands reach a ledge above that. 0 leaves only the run. | m | 1.4 | 0.8 | 2.6 |

## Zipline

Any object with the Zipline or rail behaviour set to `zipline`.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| **`zipline_speed`** | How fast it rides, when the line names no speed. | × run | 2 | 1.5 | 2.8 |
| `zipline_reach` | How far above its head it can take hold. | m | 1.6 | 1.6 | 2.2 |
| **`zipline_grab`** | `touch` takes hold of one it jumps into. `jump` waits for a press of jump near it. |  | touch | jump | touch |
| `zipline_jump` | How high it jumps off one. | × jump | 1 | 0.6 | 1.5 |

## Grapple

A rope to what the player aims at, on the grapple key.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| **`grapple_way`** | `pull` draws it in. `swing` lets it swing until the key is let go. |  | pull | pull | pull |
| **`grapple_to`** | `anything` solid, or `points` only. |  | anything | anything | anything |
| **`grapple_reach`** | How far the rope goes. | m | 28 | 15 | 40 |
| **`grapple_speed`** | How fast it draws in. | × run | 2.8 | 1.6 | 3.8 |
| `grapple_reel` | How fast the rope shortens on a swing. | × run | 0.12 | 0.12 | 0.12 |
| `grapple_rest` | How long before the next throw, once it lets go. | s | 0.6 | 0.6 | 0.2 |
| `grapple_holds` | `true` lets go of the rope with the key. `false` throws on one press and lets go on the next. |  | true | true | true |

## Rail grind

Landing on any object with the Zipline or rail behaviour set to `rail`.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| `rail_least` | The slowest it grinds on the level. | × run | 1.2 | 0.9 | 1.6 |
| **`rail_top`** | The most it gets to going down. | × run | 3.2 | 1.8 | 4.5 |
| `rail_reach` | How near a rail it must land. | m | 0.9 | 0.9 | 1.4 |
| `rail_slope` | How much a slope speeds it up or slows it. | share of gravity | 1 | 1 | 1 |
| `rail_jump` | How high it jumps off one. | × jump | 1.1 | 0.9 | 1.5 |

## Landing roll

A long fall turns into a roll that keeps its speed.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| `roll_when` | `always` rolls out of every long fall. `slide` needs the slide key held as it lands. |  | always | always | always |
| **`roll_drop`** | How far a fall must be. | m | 3 | 2.5 | 5 |
| `roll_speed` | The slowest it leaves a roll. | × run | 1 | 0.8 | 1.3 |

## Dash

A burst of speed on the dash key, on the ground or once in the air.

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| **`dash_speed`** | How fast. | × run | 2.6 | 2.6 | 3.2 |
| `dash_time` | How long. | s | 0.16 | 0.16 | 0.16 |
| **`dash_rest`** | How long before the next. In the air it has one until it lands. | s | 1 | 1 | 0.6 |

## What it keeps between moves

| Name | What it is | In | Arcade | Realistic | Cartoon |
| --- | --- | --- | --- | --- | --- |
| `carry` | Whether it keeps the speed a move won once the move is over. |  | true | true | true |
| **`carry_loss`** | How much of that it loses each second on the ground. | × run each second | 0.5 | 1.4 | 0.25 |
| `flow` | Whether stringing different moves together makes it faster. |  | true | false | true |
| **`flow_speed`** | How much faster at the most. 1 is no faster. | times its speed | 1.25 | 1.05 | 1.45 |
| `flow_time` | How long it keeps its flow after a move. | s | 4 | 4 | 6 |
| `fit_to_size` | Whether lengths grow and shrink with the character. `false` reads them as plain metres. |  | true | true | true |

Names in **bold** are settings of their own. One left unset takes the
style's number, and changes with it.

Moves the styles leave off: arcade leaves the dash off, realistic leaves
the grapple, the rails and the dash off, and cartoon has them all.

## Keys

| Name | What it is | At first |
| --- | --- | --- |
| `slide_key` | The control that slides. | the character's own crouch |
| `grapple_key` | The control that throws the rope. | `grapple`, on F and the right trigger when they are free |
| `dash_key` | The control that dashes. | `dash`, on Q and a free pad button |

These name the game's controls, not keys. To change the key itself, change
the control in the game's settings.

## Floors and walls

The **Parkour surface** behaviour on an object says what its floor and
walls allow. Nothing needs it: what has none allows everything.

| Setting | What it is |
| --- | --- |
| `vault` | running goes over it or up onto it as over anything else, jump only when a player jumps at it, as suits a car they may want to get into, and off never. |
| `wall_run` | Off, nobody runs along it. |
| `wall_climb` | Off, nobody runs up it. |
| `grapple` | Off, a rope takes no hold of it. |
| `slip` | How much it slows a slide: 1 as any ground, 0 not at all, 3 like sand. |
