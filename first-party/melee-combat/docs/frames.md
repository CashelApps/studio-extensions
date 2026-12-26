# Practice and frame data

Watch any string of moves, and see how each move compares. Pick whose moves
at the top: the ones **In the editor**, **A style**, **A fighter** or
**A weapon**.

## Practise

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

## Frame data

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
