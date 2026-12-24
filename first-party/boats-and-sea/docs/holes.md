# Holes

Try a hole before a player finds it. Pick the hold, how big the hole is,
how low it lies and how many people bail, then move **Moment** from when
it happens to when it ends. The drawing shows the water in each hold and
the way the boat settles.

A hole well under the waterline lets water in faster than one near the
top. Water over the wall between two holds floods the next one, so low
walls sink a boat that high ones would save. A pump keeps up with a small
hole and not with a big one.

In play a hard knock on rocks or another boat opens a hole, and so does a
weapon's hit. Holding the work key near it plugs the hole, then bails.

```cashel-call
{
  "tool": "read_holes",
  "arguments": {"design": "trawler", "hole_hold": 1, "hole_size": 60},
  "expect": {"says": "in the bow", "changes": false}
}
```
