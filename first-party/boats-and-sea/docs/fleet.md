# Fleet

Every boat in the game, with what it is, who sails it and how it lies.
**Refit** opens a boat's design to change it where it lies.

Give a boat a skipper and the game sails it by itself, tacking when it
must and steering round land and other boats:

- **Round** its marks in turn, for ever or for some laps. With no marks
  of its own it takes the race's buoys.
- **Follow** another boat at a distance, as an escort does.
- **Chase** a boat, for pirates and coastguards.
- **Run from** a boat, for smugglers.
- **Hold** its place.

A player who takes the helm of a boat with a skipper sails it, and the
skipper has it back when they let go. **The player sails her** takes the
skipper off for good.

```cashel-call
{
  "tool": "read_fleet",
  "expect": {"says": "There are no boats in the game yet", "changes": false}
}
```

Give a boat a skipper by its name. This example's game has no Kestrel, so
it says so and changes nothing:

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
  "tool": "set_skipper",
  "arguments": {"skipper_boat": "Kestrel", "skipper_mode": "chase", "skipper_target": "Gannet"},
  "expect": {"stops": "Kestrel isn't one of the Dockyard's boats"}
}
```
