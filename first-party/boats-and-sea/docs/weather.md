# Weather

A weather plan is a list of weathers that follow one another as the game
plays. Each one sets the wind, and the waves, clouds, rain and fog go
with it. Sails and boats feel every gust.

Start from a ready-made plan, such as a calm bay, trade winds, a squall
line or a hurricane with its eye in the middle. Then change it: how hard
it blows, for how long, where from, and whether it brings thunder, rain
or fog. The forecast shows the wind and the waves minute by minute.

Above it is the weather itself, on a copy of your game with one of its
boats in it. Drag **Moment** to any point of the plan, or let it play on
from there. Your game takes the plan only when you press **Put it in the
game**.

- **Waves** is how high they stand for the wind: 100% is the open ocean,
  50% a sheltered sea.
- **Gusts** is how far the wind rises and falls around its strength.
- **Goes round again** starts the plan over at its end. Off, the last
  weather stays.

A plan is a line of words too. Each weather is a force, its seconds, and
where it blows from if that changes:

```text
breeze 120 from west, storm 180 from north-west with lightning, repeat
```

The forces are calm, light air, light, gentle, breeze, fresh, strong,
near gale, gale, severe, storm, violent and hurricane, or a number from 0
to 12. A weather can bring `with lightning`, `with rain` or `with fog`,
or stay `dry`.

Read a plan as a forecast first:

```cashel-call
{
  "tool": "read_weather",
  "arguments": {"plan": "breeze 120 from west, storm 180 from north-west with lightning, repeat"},
  "expect": {"says": "5 minutes of weather", "changes": false}
}
```

Open a ready-made one on the page to change it:

```cashel-call
{
  "tool": "pick_weather",
  "arguments": {"ready": "squall"},
  "expect": {"says": "Squall line is on the page", "changes": false}
}
```

Put a plan in the game:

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
  "tool": "set_weather",
  "arguments": {"plan": "breeze 120 from west, storm 180 from north-west with lightning, repeat"},
  "expect": {"says": "moderate breeze, then storm", "changes": true, "game_has": "breeze 120 from west"}
}
```
