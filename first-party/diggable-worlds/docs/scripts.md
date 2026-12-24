# Scripts and other plugins

Quests, crafting, chests and your own scripts can use what players dig
without knowing how bags or tools work.

## Ask and give

```luau
local digging = require(game.ReplicatedStorage["contract-digging-1"])

-- A workbench: a player near it presses craft and ten iron becomes a gear.
function on_tick(self, dt)
    local x, y, z = game.position_xyz(self)
    local player = game.nearest(x, y, z, 3, "digger")
    if player and game.pressed(player, "craft") and digging.take(player, "Iron ore", 10) then
        game.set(player, "crafts.gears", game.get(player, "crafts.gears") + 1)
    end
end
```

- `digging.holds(who, item)`: how many of an item somebody carries.
- `digging.give(who, item, amount)`: puts some in their bag, and answers how
  many fitted.
- `digging.take(who, item, amount)`: takes that many out, or none when they
  carry fewer, and answers whether it did.
- `digging.light(charge)`: lights a charge or a barrel, for a lever or a trap.

An item is named as players read it, such as `Iron ore`.

## Listen

| Event | When | What it carries |
| --- | --- | --- |
| `digging_dug` | Somebody took a bite | `volume`, `depth`, `item`, `amount`, `ore` |
| `digging_full` | Their bag was too full | |
| `digging_too_hard` | Their tool can't dig it | |
| `digging_ping` | A detector found ore | |
| `digging_sold` | A shop bought their haul | `money`, `amount` |
| `digging_upgraded` | They bought a tool, a bag or a charge | `what`, `name` |
| `digging_too_dear` | They can't pay for it yet | `what`, `name`, `short` |
| `digging_blast` | A charge went off | `volume`, `radius` |
| `digging_returned` | A rock grew back | |
| `digging_nothing_to_place` | They have no ground to put back | |

Each is aimed at whoever did it, except a blast and a rock that grew back,
which are aimed at the charge and the rock. A script on the player hears its
own, and reads what it carries with `game.event_data()`:

```luau
function on_event(self, name)
    if name == "digging_dug" and game.event_data().ore then
        game.set(self, "quest.ore_found", game.get(self, "quest.ore_found") + 1)
    end
end
```

Use them for sounds, achievements, quest steps and statistics.
