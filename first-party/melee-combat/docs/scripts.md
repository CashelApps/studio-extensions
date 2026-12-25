# Using it from your own scripts

The plugin works with no code at all. A script, or another plugin, can also
hear what happens in a fight and tell fighters what to do.

## Hear a fight

Whoever is struck gets one of these events, with `by`, `who`, `points` and
`move`: `melee_hit`, `melee_blocked`, `melee_parried`, `melee_dodged` and
`melee_broken`. `melee_down` says somebody was knocked to the ground, and
`melee_took`, with `who`, `style`, `power` and `weapon`, that somebody
changed what they fight with.

A blow a fighter threw also says `weapon`, the id of the Weapon it was thrown
with, `at`, where it met them, `from`, the middle of whoever threw it, and
`reach`, how far from there it could have gone. A trap's blow has none of
the four.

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

A fighter is named by its number, as `game.find` answers it, or by the part
a script holds, such as `script.Parent` or what a `Touched` met.

Make the game's first fighter before a script asks for this. That is when
the game starts to keep a fight's numbers, and a script that names them
sooner is turned down with "'melee.stamina' is not a field this game
declares".

- `order(fighter, what, seconds)` does what the events above do.
- `strike(target, by, points, shape)` hits anything with health and answers
  `hit`, `blocked`, `parried`, `dodged`, `broken` or `missed`.
- `stagger(fighter, seconds)` leaves a fighter open.
- `take_up(fighter, style, power)` puts another style in its hands, as when
  it picks up a spear. `power` is how hard it hits with it, and `""` gives it
  back the style it was made with. `style(fighter)` says what it has now.
- `take_weapon(fighter, weapon, power)` puts one of your game's
  [Weapons](weapons.md) in its hands, by its id or its name. `power` is how
  hard it hits with it, and `""` gives back the one it was made with.
  `weapon(fighter)` answers the id of the one it holds.
- `doing(fighter)`, `is_guarding(fighter)` and `target(fighter)` say what it
  is up to, and `move(fighter, name)` gives a move's numbers.

A chest that hands over a weapon, whichever one its name says:

```luau
local Melee = require(game.ReplicatedStorage["contract-melee-1"])

script.Parent.Touched:Connect(function(who)
	if Melee.take_weapon(who, "Hunter's Spear") then
		game.destroy(script.Parent)
	end
end)
```

`game.data(Melee.weapon(hero))` reads everything the held one says, such as
its `power` or its `picture` for a bag or a shop.

Everything a fight changes is kept as the game's own state, so fights play
the same online, in replays and when rolled back.

```cashel-call
{
  "tool": "list_styles",
  "arguments": {},
  "expect": { "changes": false, "says": "Eleven styles" }
}
```
