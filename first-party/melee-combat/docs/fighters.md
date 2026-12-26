# Fighters

Who can fight in your game. Three tabs along the top: **Make a fighter**, the
ones **In your game**, and the **Bars on screen**.

## Make a fighter

Pick one of eleven **styles**: Fists, Kickboxer, Sword, Greatsword, Daggers,
Spear, Sword and shield, Hammer, Axe, Claws or Staff. Three bars
under them give the picked style's speed, reach and power, each out of 100.

**Also carries** gives the player a second and a third weapon, and one
button that goes through them in turn. Each is a whole style: its own
moves, reach and combos, and its own weapon in the hand. The weapons your
game owns are on [Weapons](weapons.md), and a fighter can hold or carry any
of them.

Then pick how the fight **feels**:

- **Balanced**: blows as written, some stamina, a roll and a fair parry.
- **Arcade**: fast and forgiving. It never tires and flies to its rival.
- **Weighty**: slow and heavy. Swings cost stamina and mistakes hurt.
- **Duel**: strong guards, quick sidesteps, and parries that win the fight.
- **Brawl**: one against a crowd. Hard to stagger, and rivals go flying.

**Watch it fight**, on the right, plays the style on a copy of your game with
your own character. Your game stays as it is until you press the button.

**Who fights** says who gets the moves:

- **The player** gets the style and a button for each kind of attack. It
  keeps the health it has, or gets 100. The engine's own melee weapon comes
  off, since these moves take its place. The banner lists the buttons.
- **A partner** is a copy of the player beside them, to practise on. Pick
  what they do: stand still, block, swing slowly, parry, dodge or fight.
- **A rival** walks up and fights, and leaves play when beaten.
- **An object** you pick, such as an animal, a guard or a robot. If it thinks
  for itself already, it keeps its brain.

Pressing again with another style or feel changes the same fighter. One
Undo takes a press back. A fighter's settings are on its **Melee fighter**
behaviour in Customize, and its looks are on **Fight looks**.

### Bodies, clips and sprites

A model with a skeleton needs no animations. Its hands, feet, chest and head
are moved through every punch, cut, block, roll and fall. So is a body of
jointed parts, when its parts are named for what they are, such as `arm-left`,
`hand-left`, `leg-left`, `boot-left` and `torso`. When the model or
sprite has clips, name them in **Clips** on Fight looks, such as
`light: Slash, guard: Block, hurt: Hit`, and those are played instead. A
blow it stands through plays `struck`, or `hurt` when that isn't named. The
worked-out poses use rig controls 3 to 7, so keep those free on a fighter.
A thing with no skeleton still draws its swings, sparks and guard.

A fighter with nothing in its hands is drawn holding what its style fights
with: a sword, a spear, a shield and so on. **Weapon** on Fight looks picks
another or none, and **Weapon colour** is its metal. A weapon the game
gives it to hold, or a sprite's own clip, takes its place.

A fighter in a seat, at a wheel, a tiller or an oar, doesn't fight until it
gets up. It can still be hit.

The same press, as the assistant makes it. The first one in a game also
brings the plugin's game parts into it:

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    }
  ],
  "tool": "make_fighter",
  "arguments": {
    "style": "sword",
    "feel": "balanced"
  },
  "expect": {
    "changes": true,
    "says": "Hero can fight now, with the sword style"
  }
}
```

Showing a style in the popup, as pressing its card does:

```cashel-call
{
  "tool": "pick",
  "arguments": {
    "show": "style",
    "style": "greatsword"
  },
  "expect": {
    "changes": false
  }
}
```

## In your game

Every object that fights: its style or how many moves of its own it has, its
health, whether a player or a routine controls it, and its team.

- **Tune** opens its settings beside the list: how hard, fast and far it
  hits, its stamina, its block, its parry and its dodge. Over them it throws
  its own moves on a copy of your game, so you see what a setting does.
- **Edit combos** opens its moves in the [Combo editor](combos.md).
- **Frame data** shows them on [Practice](practice.md).

Yellow lines say what would stop it fighting well, such as an attack button
the game doesn't have, or no health to lose.

### Who hurts whom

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

### Settings worth knowing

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

### Crowds and online games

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

## Bars on screen

Adds the player's health and stamina, the health of whoever they fight, and
a combo count to the game's HUD. Pick one of five looks to start from:
Plain, Pixel, Storybook, Sci-fi or Cartoon. **In the corner** puts your bars
low on the left and the rival's at the top in the middle. **Along the top**
puts one on each side, as a one-on-one fighting game does. Beside the
choices, a fight plays on a copy of your game with the bars on its screen.

Health that was just lost stays a moment before it runs down, and the bar
beats when little is left. The rival's bar shows while the player is locked
on to somebody or trading blows with them.

The bars are one block in `screens/hud.html`, between
`<!-- melee-combat:bars -->` and `<!-- /melee-combat:bars -->`. Pressing
again replaces that block and nothing else. Its colours, corners and font
are the `--mc-` variables at the top, so the game's own style can restyle
them. A HUD of your own can read the same numbers, from 0 to 1 and below 0
when there is nothing to show: `me.melee_fx.health`, `me.melee_fx.stamina`
and `me.melee_fx.rival`. `me.melee.combo` counts the hits.

```cashel-call
{
  "tool": "add_bars",
  "arguments": { "bars_look": "sci_fi", "bars_place": "versus" },
  "expect": { "changes": true, "says": "Added the fight bars" }
}
```
