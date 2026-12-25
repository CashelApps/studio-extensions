# In your scripts

You can build a whole game on the boats without a script. When you want
one, everything a boat knows is there to read, and every big moment
raises an event.

## Events you can hear

Each event goes to the object it is about, and to every rule.

| Event | It is about | When |
| --- | --- | --- |
| `boats_aboard`, `boats_ashore` | the player | They step on a boat, or off it. |
| `boats_hit` | the boat | Something holes it. The data has `hold`, `side` and `square_centimetres`. |
| `boats_patched` | the boat | A hole is plugged. The data has `hold`. |
| `boats_fit`, `boats_holed`, `boats_flooding`, `boats_sinking`, `boats_sunk`, `boats_capsized` | the boat | Its state changes to that one. |
| `boats_righted` | the boat | It comes back up after a capsize. |
| `boats_mark`, `boats_lap`, `boats_finished` | a boat with a skipper | It rounds a mark, ends a lap, or ends its last. |
| `boats_race_start`, `boats_race_over` | the race | The count ends, or every boat is home. |
| `boats_race_mark`, `boats_race_lap`, `boats_race_finish` | a boat racing | The data has `place`, `lap` and `seconds`. |
| `boats_wind_rises`, `boats_wind_drops` | the weather's object | The data has the new `force` and its `word`. |
| `boats_lightning` | the weather's object | The data has `x`, `z` and how many `metres` off it struck. |

## Events you can send

Send these to the object they are for.

| Event | To | What it does |
| --- | --- | --- |
| `boats_hole` | a boat | Holes it at `x`, `y`, `z` in the world, `square_centimetres` wide. |
| `boats_mend` | a boat | Mends every hole and dries its holds. |
| `boats_weather` | the weather's object | Plays the `plan` you send, or goes back to its own when you send none. |
| `boats_restart` | a race, or a boat with a skipper | Starts the race or the round again. |

A reef that tears open whatever drifts onto it:

```luau
function on_touch(self, other)
	if game.get(other, "boats_hull.state") ~= nil then
		local x, y, z = game.position_xyz(self)
		game.emit_with("boats_hole", { x = x, y = y, z = z, square_centimetres = 300 }, other)
	end
end
```

A storm that breaks when the player lifts the idol:

```luau
function on_event(self, name)
	if name == "idol_taken" then
		game.emit_with("boats_weather", { plan = "gale 40, storm 200 with lightning, gale 60" }, game.find("ocean"))
	end
end
```

## Values you can read

| Value | On | What it is |
| --- | --- | --- |
| `boats_crew.helm`, `.knots`, `.heel`, `.water`, `.sinks` | the player | Whether they have the helm, and the speed, lean, flooding and seconds left of the boat they are on. |
| `boats_ship.sheet`, `.fill`, `.trim`, `.heel`, `.speed` | the boat | Its sails and how it goes. |
| `boats_hull.state`, `.water`, `.entering`, `.sinks` | the boat | 0 fit, 1 holed, 2 flooding, 3 sinking, 4 sunk, 5 capsized, and how full it is. |
| `boats_race.place`, `.lap`, `.clock`, `.best` | the player | How their boat is doing. |
| `boats_weather.force`, `.wind`, `.from`, `.left` | the weather's object | The wind now, and the seconds left of this weather. |

## Add boats as the game plays

A script can bring a boat into play: a pirate over the horizon, or a new
dinghy for each player who joins.

1. Build the boat in the Dockyard, at any clear berth.
2. Turn on its **Kept out of play as a template** setting.
3. Open **Checks** and press **Fix all**. That names the boat's design in
   **Boats to come** on the sea, so its copies are drawn from the moment
   they appear.
4. Copy it from a script by its id, at the place you want it, a little
   over the water:

```luau
function on_event(self, name)
	if name == "alarm_raised" then
		game.spawn_xyz("corsair", 120, 1, -300)
	end
end
```

## Its behaviours on your own objects

Everything the Dockyard adds is an ordinary object with behaviours, so
you can put them on things of your own:

- **Hull** holes and sinks any object whose Vehicle is a boat, even one
  you modelled yourself. Press **Fix all** on [Checks](checks.md) after
  you add it: that gives the boat somewhere to keep the water that comes
  aboard. It measures the shape the boat collides with, so a model made
  of many parts sinks as well as one block does.
- **Buoy** makes a pontoon, a channel marker or a lobster pot ride the
  waves.
- **Crew** goes on any player's character, one player or many.
- **Weather** goes on one object and moves every sail, wave and cloud.
- **Boats to come** goes on the sea, and names the designs of the boats
  your scripts add.
