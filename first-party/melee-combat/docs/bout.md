# Try a bout

Two sides fight ten times by the plugin's own rules, with no game running,
so you can weigh one style or one of your game's [Weapons](weapons.md)
against another in a moment. Each bout starts them on other moves and they
take turns to go first. The same two sides always give the same ten bouts.

The chart follows both sides' health through one of the winner's bouts, and
the table counts the blows that landed, were blocked, parried or dodged.

Beside the sides, **In your game** puts the same two on a copy of your game
and has them fight there, the first in blue and the second in orange. Once you
have pressed **Fight**, they do what they did in the bout the chart follows.
The ground, walls and bodies of your game count there too, so it can end
another way.

It answers whether a rival is far too strong for the player's style, or
whether a change in the combo editor made a style unbeatable. It can't say
how a fight feels in your hands. A long weapon wins most of these bouts,
since neither side learns to close in as a person does.

```cashel-call
{
  "tool": "try_bout",
  "arguments": { "one": "sword", "two": "spear" },
  "expect": { "changes": false, "says": "of 10" }
}
```
