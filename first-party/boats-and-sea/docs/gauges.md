# Gauges

What a player sees on screen, in one of five looks: brass, glass, chart,
pixel or cartoon.

- **The helm's gauges** show the boat from above with the wind, the
  angles it can't sail and its sail, beside its speed and the strength of
  the wind. When the boat is holed they say how full it is, how long it
  has and which key mends it.
- **The race board** has the player's place, lap and time, and an arrow
  to the next buoy.

The gauges appear only to a player at a helm or in a race, so they stay
out of the way on land. They go in the game's own screen file, between
two comments. The variables at the top of that block set their colours,
corners, font and size, for you to match them to the game. If the game
has no font yet, add one first: the gauges draw their words with it.
Cinzel suits the brass look, Barlow glass, Alegreya chart,
Pixelify Sans pixel and Fredoka cartoon, and each look uses its own font
by itself when the game has it.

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
  "tool": "add_gauges",
  "arguments": {"gauges_look": "chart", "gauges_side": "left"},
  "expect": {"says": "in the chart look", "changes": true, "game_has": "boats_crew"}
}
```
