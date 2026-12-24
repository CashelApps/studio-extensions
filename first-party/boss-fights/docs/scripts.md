# In your own scripts

Anything that takes health from a fighter counts as a hit: `game.damage`,
a projectile, another plugin's sword. It wears down its stance, starts its
phases and beats it at 0. So a game with an attack of its own needs
nothing more.

The rest is in one module, for any script of the game:

```lua
local Encounter = require(game.ReplicatedStorage["contract-encounter-1"])
```

| Call | What it does |
| --- | --- |
| `Encounter.start(arena)` | Starts an arena's fight, as if a player had walked in. A fight that was won stays won. |
| `Encounter.rematch(arena)` | Sets the fight up again, won or not, and starts it from the beginning. |
| `Encounter.stop(arena)` | Calls it off and sets it up again. Players still inside start it anew only by walking out and back in, by hitting one of its fighters, or when a script calls `Encounter.start`. |
| `Encounter.state(arena)` | `on` (waiting, fighting or won), `wave`, `waves`, `left` and `boss`. |
| `Encounter.foes(target)` | Everybody who is after them now. |
| `Encounter.doing(fighter)` | What it does: `doing` (waiting, ready, warning, striking, resting, staggered, roaring or going home), `attack`, `phase`, the `seconds` left, `stance` from 1 to 0, and `target`. |
| `Encounter.hit(target, amount, by, push)` | Takes health and throws them back, for a game with no attack yet. |
| `Encounter.stagger(fighter, seconds)` | Opens a fighter up: for a parry, or a trap it was led into. |
| `Encounter.wake(fighter)` | Wakes one that hasn't seen anybody. |
| `Encounter.bring(sheet, x, y, z, fight)` | Brings a fighter of the book in. |
| `Encounter.warn(what)` | Warns on the ground, then strikes: any shape, for any use. |
| `Encounter.spring(trap)` | Sets off a trap that waits to be asked. |

A parry, in a game whose player raises an event of its own called
`parry`: whoever does it in the last fifth of a second of a warning opens
the fighter up.

```lua
function on_event(name, source)
	if name == "parry" then
		for _, foe in ipairs(Encounter.foes(source)) do
			local now = Encounter.doing(foe)
			if now.doing == "warning" and now.seconds < 0.2 then
				Encounter.stagger(foe, 2)
			end
		end
	end
end
```

With the Melee Combat plugin in the game, its guard already takes the
sting out of a boss's blow, and it says when one was parried. This opens
the boss up too:

```lua
function on_event(name)
	if name == "melee_parried" then
		local blow = game.event_data()
		if blow and blow.by then
			Encounter.stagger(blow.by)
		end
	end
end
```

## What a fight tells the game

Each is an event any rule can hear. `game.event_data()` gives what is in
the second column.

| Event | With it |
| --- | --- |
| `encounter_wake` | `who`, `target` |
| `encounter_warn` | `who`, `target`, `attack`, `seconds`, `damage` |
| `encounter_strike` | `who`, `target`, `attack` |
| `encounter_phase` | `who`, `phase`, `name` |
| `encounter_stagger` | `who`, `seconds` |
| `encounter_calm` | `who` |
| `encounter_down` | `who`, `fighter`, `role` |
| `encounter_start` | `arena`, `fight`, `name` |
| `encounter_wave` | `arena`, `wave`, `waves` |
| `encounter_end` | `arena`, `fight`, `won`, `seconds` |

A reward, a door that opens or the music for the second phase each hang
on one of these.

```lua
function on_event(name)
	if name == "encounter_end" and game.event_data().won then
		game.emit("open_the_vault")
	end
end
```

Another plugin asks for the same thing by its contract, `encounter`
version 1, rather than by this plugin's name.
