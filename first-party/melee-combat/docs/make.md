# Make a fighter

Pick one of ten **styles**: Fists, Kickboxer, Sword, Greatsword, Daggers,
Spear, Sword and shield, Hammer, Claws or Staff. The chart beside them
shows the picked style's speed, reach and power, each out of 100.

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
are moved through every punch, cut, block, roll and fall. When the model or
sprite has clips, name them in **Clips** on Fight looks, such as
`light: Slash, guard: Block, hurt: Hit`, and those are played instead. The
worked-out poses use rig controls 3 to 7, so keep those free on a fighter.
A thing with no skeleton still draws its swings, sparks and guard.

The same press, as the assistant makes it. A game that hasn't taken the
plugin's parts yet is told to take them first, and nothing changes:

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
    "stops": "Take the Melee combat plugin's parts"
  }
}
```
