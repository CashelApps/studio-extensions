# Sailing

Pick a wind and see how the boat goes in it. She sails in a copy of your
game, and the arrows on the water round her are how far she gets in the
same time on each heading. No sailing boat goes straight into the wind, so
between the two red lines she stops and her sails shake. To get upwind you
zigzag, and the page says at which angle that pays best.

Choose **Upwind**, **Across it** or **Downwind** and press Play to watch
the crew sail her that way.

- **Best way upwind** and **Best way downwind** are the angles that gain
  the most ground, with the speed at each.
- **Lean** shows how far the wind presses the boat over, and where the
  crew start to take sail in.
- **Under power** plots the motor's push against the water's drag. The
  boat goes as fast as where the two lines cross.

A hull that never rises onto the water has a top speed set by its length.
Past that it only climbs its own bow wave, which is why the tug's big
engine tows well and wins no races.

The live view has a tool of its own, `show_boat`, which works only there.
Anywhere else it stops and changes nothing:

```cashel-call
{
  "tool": "show_boat",
  "arguments": {"design": "sloop", "show": "sailing"},
  "expect": {"stops": "To put a boat in the game, use build_boat"}
}
```

Read the same figures in words:

```cashel-call
{
  "tool": "read_sailing",
  "arguments": {"design": "sloop", "wind_force": 5},
  "expect": {"says": "Under sail in force 5", "changes": false}
}
```
