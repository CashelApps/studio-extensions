# Make a fighter

Pick one of eleven **styles**: Fists, Kickboxer, Sword, Greatsword, Daggers,
Spear, Sword and shield, Hammer, Axe, Claws or Staff. The chart beside them
shows the picked style's speed, reach and power, each out of 100.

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

## Bodies, clips and sprites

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
    "style": "greatsword"
  },
  "expect": {
    "changes": false,
    "says": "Showing Greatsword"
  }
}
```
