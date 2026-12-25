# Frame data

How a fighter's moves compare, or a Weapon's, or a style's. Times are in ticks, and a
game runs 60 ticks a second unless its own setting says otherwise.

- The bars show each move's wind-up, the moment it can hit, and its rest.
- **On hit** is how many ticks sooner than its rival the fighter can act
  after the move lands. Green is ahead.
- **On block** is the same when it is blocked. Far below 0 means a blocked
  move leaves it open.
- The best string is the hardest run of follow-ups a rival can't block
  their way out of, and the buttons that throw it.

Notes under the table point out moves nothing leads to, moves with no way to
follow up, and strings that never let the other side act.

```cashel-call
{
  "tool": "frame_data",
  "arguments": { "style": "sword" },
  "expect": { "changes": false, "says": "best string" }
}
```
