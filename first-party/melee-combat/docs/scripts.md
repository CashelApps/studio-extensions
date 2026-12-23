# Using it from your own scripts

The plugin works with no code at all. A script, or another plugin, can also
hear what happens in a fight and tell fighters what to do.

## Hear a fight

Whoever is struck gets one of these events, with `by`, `who`, `points` and
`move`: `melee_hit`, `melee_blocked`, `melee_parried`, `melee_dodged` and
`melee_broken`. `melee_down` says somebody was knocked to the ground.

```luau
function on_event(object, name, source, note)
	if name == "melee_parried" then
		game.emit("cheer", object)
	end
end
```

## Tell a fighter what to do

A fighter no player holds takes orders as events: `fight_light`,
`fight_heavy`, `fight_special`, `fight_dodge`, `fight_parry`, `fight_guard`
and `fight_stop`. It also hears the same words after `bt_`, so an order in
the Behaviour trees plugin works as it is. The fighter does the fighting;
what walks it about and picks a moment stays yours.

## Ask for more

```luau
local Melee = require(game.ReplicatedStorage["contract-melee-1"])

-- A swinging log that can be blocked or dodged like any other blow.
local how = Melee.strike(hero, log, 25, "slam")
if how == "dodged" then
	Melee.stagger(log_keeper, 1)
end
```

- `order(fighter, what, seconds)` does what the events above do.
- `strike(target, by, points, shape)` hits anything with health and answers
  `hit`, `blocked`, `parried`, `dodged`, `broken` or `missed`.
- `stagger(fighter, seconds)` leaves a fighter open.
- `doing(fighter)`, `is_guarding(fighter)` and `target(fighter)` say what it
  is up to, and `move(fighter, name)` gives a move's numbers.

Everything a fight changes is kept as the game's own state, so fights play
the same online, in replays and when rolled back.

```cashel-call
{
  "tool": "list_styles",
  "arguments": {},
  "expect": { "changes": false, "says": "Ten styles" }
}
```
