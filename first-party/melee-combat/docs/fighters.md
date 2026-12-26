# Fighters

Every object that fights: its style or how many moves of its own it has, its
health, whether a player or a routine controls it, and its team.

- **Tune** opens its settings beside the list: how hard, fast and far it
  hits, its stamina, its block, its parry and its dodge. Over them it throws
  its own moves on a copy of your game, so you see what a setting does.
- **Edit combos** opens its moves in the [Combo editor](combos.md).
- **Frame data** shows them on [Practice and frame data](frames.md).

Yellow lines say what would stop it fighting well, such as an attack button
the game doesn't have, or no health to lose.

## Who hurts whom

**Whom it hits** on the Melee fighter behaviour decides:

- **rivals**: anyone on another team. Where no team is set, players and
  everyone else are rivals.
- **everyone**, **players** or **others** say it outright.

Two fighters of one team never hurt each other. Anything with health can be
hurt, whether it fights or not. A crate without health is only pushed.

**Fights only** names one object and comes before all of that, for a duel or
a hunter. The fighter goes for that one, and its blows pass everyone else by.

```cashel-call
{
  "tool": "list_fighters",
  "arguments": {},
  "expect": { "changes": false, "says": "no melee fighter yet" }
}
```

## Settings worth knowing

- **Power** scales every blow. Moves are written for something with 100
  health, so a rival with 3 health wants a player's power near 0.1. Make the
  fighter works this out for you.
- **Balance** is what a brute or a boss can take before a blow staggers it.
  At 0 every blow does.
- **Parry window** and **Dodge safe time** are how forgiving those two are.
- **Weapon** is the one of your game's [Weapons](weapons.md) it holds. Its
  numbers count on top of the fighter's own, and its moves take the place of
  the style's.
- **Also carries** is what else it can fight with, such as `spear, axe 1.4`,
  where a number is how hard it hits with that one. One of your game's Weapons
  goes there by its id, such as `spear, iron-sword`, or `weapon:axe` where its
  id is also the name of a style. **Next weapon button**
  changes to the next. A game where weapons are found or bought leaves both
  blank and has a script call `take_up`, as [the scripts page](scripts.md)
  shows.
- **Closing in** is how much further than a move's own step a fighter goes
  to reach whoever it aims at. At 0 the player has to walk up first.
- **Plays by itself** is a routine, such as `come 1.5, light, light, heavy,
  wait 1`. Its steps are light, heavy, special, dodge, guard, parry, wait,
  near, come and home. `home` has it walk back to where it began, so blows
  don't push a sparring pair off across the map. `rise 3` gets a beaten
  partner back up after 3 seconds.

## Crowds and online games

One swing hits everybody in its way, once each. In a big crowd it meets them
over a few ticks, so eight round a spin feel it one after another, all inside
a tenth of a second.

Alone, ten can fight at once with room to spare. Online, a game may have to
run each tick again, so it gives its scripts about a ninth of the time:

- **Make a fighter** sets the World's **Call share** to what a swing
  needs there, so no blow is cut off. Changed the World's game steps a second
  since? Make the fighter again.
- Four or five can fight at once at 60 steps a second, and two or three at 120.
  For a bigger fight online, give the World 60.
