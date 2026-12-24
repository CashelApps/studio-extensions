# From a script

The workshop sends the game these events:

| Event | When | Says |
| --- | --- | --- |
| `workshop_opened` | a player opens the workshop | `weapon` |
| `workshop_changed` | a build changes | `code`, `weapon` |
| `workshop_bought` | a part or a finish is bought | `id`, `kind`, `price` |
| `workshop_found` | one is picked up in the world | `id` |
| `workshop_fired` | a flat game's blaster fires | `loaded` |

It has a module of its own for the other way round. On the player:

```luau
local workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_event(self, name, source)
	if name == "boss_beaten" then
		workshop.give(game.player(self), "long_barrel")
		workshop.tell(self, "The long barrel is yours.")
	end
end
```

- `workshop.give(player, id)` gives a player a part or a finish for good.
- `workshop.open(body)` and `workshop.shut(body)` open and close the bench.
- `workshop.tell(body, words)` shows the player a line for a few seconds.
- `workshop.build_of(weapon)` reads what is on a weapon, and
  `workshop.wear(weapon, build)` puts a build on it.

An enemy's weapon can start as any build: on its **Workshop weapon**, set
**Starts as** to a ready-made build's id, a share code or `random`.
