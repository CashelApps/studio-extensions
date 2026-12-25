# Holes

Try a hole before a player finds it. Pick the hold, how big the hole is,
how low it lies and how many people bail, then move **Moment** from when
it happens to when it ends. The boat lies in a copy of your game with her
side seen through, so you see the water in each hold and how she settles.
Press Play and she goes on filling from that moment. The game itself never
changes.

A hole well under the waterline lets water in faster than one near the
top. Water over the wall between two holds floods the next one, so low
walls sink a boat that high ones would save. A pump keeps up with a small
hole and not with a big one.

In play a hard knock on rocks or another boat opens a hole, and so does a
weapon's hit. Holding the work key near it plugs the hole, then bails.

A game can start with a boat already in trouble. Write what is wrong in
**Damage it starts with**, on the boat's Hull behaviour, such as `hold 2,
hole 60, high -0.4, water 35`: the hold counted from the bow, the hole in
square centimetres, how high it is from the middle of the hull in metres,
and how full the hold is out of 100.

```cashel-call
{
  "tool": "read_holes",
  "arguments": {"design": "trawler", "hole_hold": 1, "hole_size": 60},
  "expect": {"says": "in the bow", "changes": false}
}
```
