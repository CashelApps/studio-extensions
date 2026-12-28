# From your scripts

The levels, abilities and loot all run by themselves. Your own scripts can
ask for more: give experience for a quest, open a door for a level 10 hero,
drop a boss's treasure where you like.

```lua
local Rpg = require(game.ReplicatedStorage["cashel-skills_loot-rpg"])

function on_touch(shrine, hero)
	if Rpg.is_hero(hero) then
		Rpg.give_xp(hero, 50)
	end
end
```

## Heroes

| Call | What it does |
| --- | --- |
| `Rpg.is_hero(object)` | Whether it has levels. |
| `Rpg.level(hero)` | Its level. |
| `Rpg.set_level(hero, level, points)` | Sets the level. With `points` true it also brings the points. |
| `Rpg.give_xp(hero, amount)` | Gives experience. Answers how many levels it rose. |
| `Rpg.stat(hero, "strength")` | One of its stats, with all it wears and knows. |
| `Rpg.set_class(hero, "mage")` | Makes it that class. |
| `Rpg.rank(hero, "cleave")` | How many ranks of a skill it has. |
| `Rpg.learn(hero, "cleave")` | Learns the next rank with its points, or answers false and why not. |
| `Rpg.raise(hero, "strength", 1)` | Puts stat points in a stat. |
| `Rpg.reset(hero)` | Gives every spent point back. |
| `Rpg.save(hero)`, `Rpg.forget(hero)` | Saves it now, answering whether it could, or forgets what was saved. |

## Abilities

| Call | What it does |
| --- | --- |
| `Rpg.use(hero, "fireball", x, y, z)` | Uses an ability at a place, whether or not it is known. Leave the place out to aim as the hero aims. It costs what it costs but waits for no cooldown: when to use it is up to your script. |
| `Rpg.land(by, target, "fireball", share)` | Lands an ability on one object. For abilities whose kind is *A script of your own*. |
| `Rpg.set_slot(hero, 2, "fireball")` | Puts an ability on the hotbar. |
| `Rpg.left(hero, 2)` | The seconds until that slot is ready. |

### An ability of your own

An ability whose kind is *A script of your own* costs, waits, aims and shows
like any other. Then your script does what it is for. This one waters every
flower bed in its circle:

```lua
function on_event(name)
	local used = if name == "ability_used" then game.event_data() else nil
	if used and used.ability == "sprinkle" then
		for _, bed in ipairs(game.nearby(used.x, used.y, used.radius, "bed")) do
			game.set(bed, "bed.water", used.amount)
		end
	end
end
```

`amount`, `reach` and `radius` already have the hero's skills and gear in
them, so a better watering can waters more.

## Gear and loot

| Call | What it does |
| --- | --- |
| `Rpg.drop("boss", x, y, z, level, luck, scatter)` | Rolls a table and lays what it gives round a place. |
| `Rpg.fill(holder, "chest", level, luck)` | Rolls a table straight into a bag. |
| `Rpg.give(holder, "sword", 1)` | Puts an item in a bag. |
| `Rpg.roll(holder, slot, level, luck, "rare")` | Rolls plain gear, of that rarity or better. |
| `Rpg.wear(hero, slot)` | Puts on what a slot holds. |
| `Rpg.worn(hero)` | What it wears. |
| `Rpg.open(hero, chest)`, `Rpg.close(hero)` | Shows or shuts the chest screen. |
| `Rpg.sort(holder)` | Puts a bag in order. |

## Looks

`Rpg.ring`, `Rpg.flash`, `Rpg.line` and `Rpg.number` draw the plugin's rings,
bursts, bolts and hit numbers for effects of your own.

## What your scripts can hear

Each comes to a rule's `on_event(name, source, target)`, with the hero or chest
it is about as its `target`, and to that hero's or chest's own scripts. What
more it says is in `game.event_data()`:

| Event | What `game.event_data()` holds |
| --- | --- |
| `level_up` | `level`, and `gained`: how many at once. |
| `skill_learnt` | `skill` and `rank`. |
| `class_chosen` | `class`. |
| `ability_used` | `ability`, where it lands (`x`, `y`, `z`, and `on`: whom), and its `amount`, `reach` and `radius` after skills and gear. |
| `ability_refused` | `ability`, and `why`: `empty`, when the hero hasn't enough of the bar it costs. |
| `treasure_opened` | `by`: who opened it. |
| `treasure_locked` | `by`: who tried it, and `needs`: the key it wants. |

```lua
function on_event(name, source, target)
	if name == "level_up" and game.event_data().level == 10 then
		game.emit("open_the_gate", target)
	end
end
```

A quest that wants three wolves beaten, a sound for a level or a trophy for a
first legendary all start from one of these.
