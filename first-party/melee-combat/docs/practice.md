# Practice

Watch moves on a copy of your game and weigh them against each other. Three
tabs along the top: **Frame data** for strings and their numbers, **Try a
bout** for one side against another, and **Every blow** to look one up.

## Frame data

Watch any string of moves, and see how each move compares. Pick whose moves
at the top: the ones **In the editor**, **A style**, **A fighter** or
**A weapon**.

### Practise

Each card is a string the moves make, with the buttons that throw it and its
damage. Press one, and beside it your own character throws only that string,
over and over, on a copy of your game. **Every string** goes through them all,
with a dodge and a guard between. **Best** marks the hardest run of follow-ups
a rival can't block their way out of.

Moves of a Weapon, or drawn from one in the [Combo editor](combos.md), are
thrown with it in hand. Its reach, pace and power count. For the moves in the
editor, **Thrown with** changes which Weapon that is.

**What the partner does** changes who it is thrown at: somebody who stands
still, blocks, parries, dodges, swings slowly or fights back.

### The numbers of each move

Times are in ticks, and a game runs 60 ticks a second unless its own setting
says otherwise.

- The bars show each move's wind-up, the moment it can hit, and its rest.
- **On hit** is how many ticks sooner than its rival the fighter can act
  after the move lands. Green is ahead.
- **On block** is the same when it is blocked. Far below 0 means a blocked
  move leaves it open.

**Watch** on a row throws that one move over and over, and its numbers show
under the strings.

Notes under the table point out moves nothing leads to, moves with no way to
follow up, and strings that never let the other side act.

```cashel-call
{
  "tool": "frame_data",
  "arguments": { "style": "sword" },
  "expect": { "changes": false, "says": "best string" }
}
```

## Try a bout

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

## Every blow

A list to look things up in while you draw combos. Each of the 24 kinds of
blow comes with the numbers a move starts from: its wind-up, damage, reach and
what it is good for. Press **Watch** on one and your own character throws it
at a partner on a copy of your game, with what it is good for and the styles
that use it beside it. Below them are the numbers and marks a move can change,
and the words that say when a follow-up counts.

- **Hands**: jab, cross, hook, uppercut, elbow, flurry, slam, bash.
- **Legs and body**: knee, kick, roundhouse, sweep, stomp, tackle, dive.
- **A blade, a stick or a spear**: slash, backslash, rising, overhead,
  thrust, spin.
- **Animals and monsters**: swipe, bite, pounce.

A slash is drawn with whatever the fighter holds, or with its hand.
[Moves in words](moves.md) has the same words with examples.

```cashel-call
{
  "tool": "list_blows",
  "arguments": {},
  "expect": { "changes": false, "says": "24 kinds of blow" }
}
```
