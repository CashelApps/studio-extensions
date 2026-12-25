# Race

Lays a race on the water in front of a boat: a start line, numbered
buoys, laps, a countdown and up to seven rivals the game sails. The
course is turned to the wind, so its first leg is the right one for its
shape, and it keeps to water deep enough for every boat in it.

- **Up and down** beats into the wind and runs home. Real dinghies race
  this one.
- **Triangle** is a beat and then two fast reaches.
- **Round** is an even ring, fair to motor boats and in any wind.
- **Slalom** weaves down a line of buoys and back.
- **Out and back** goes round one far buoy.

The page shows the course on a copy of your game, seen from above, with
its legs, its buoys by number and the wind. Change the laps, the length or
the rivals and it is laid again. Press **Make it** to put it in the game.

The rivals wait on the line until a player takes a helm. Then the count
begins. The race keeps every boat's lap, time and place, and the
[gauges](gauges.md) show them.

Laying another course replaces this one, and **Take the race away**
removes its line, buoys and rivals. Your own boats stay.

A race needs a boat to lay it in front of. In a game with none, it says
so and changes nothing:

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "sea", "name": "Sea"},
    {"edit": "create_object", "object": "ocean", "name": "Ocean", "parent": {"scene": "sea"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "water"}, "value": {"text": "ocean"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "shape"}, "value": {"text": "plane"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "scale"}, "value": {"vector3": [2000.0, 1.0, 2000.0]}}
  ],
  "tool": "lay_course",
  "arguments": {"course": "triangle", "course_laps": 2, "course_rivals": 3},
  "expect": {"stops": "Put a boat in the game first"}
}
```
