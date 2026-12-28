# Slide

Crouching while it runs drops the character into a slide, low enough for a
gap it can crouch under. A slide speeds up downhill and slows on the level.
Jumping out of one goes further than a jump from a run. Crouch pressed in
the air slides on landing, so nobody has to time it.

The page shows a copy of your character sliding under a beam, live. The
yellow measure is how far one slide goes for it.

- **Push** is how much faster than its run the slide starts.
- **Grip** is how fast it slows. Turn it down for ice, up for mud.
- **Steering** is how far the player can turn it.

To make one floor slippery or slow, give that floor the **Parkour surface**
behaviour and change its slip. The style's numbers and the rest of the
slide's are in [Tuning](tuning.md#slide).

Before a character has parkour, tuning says so and changes nothing:

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "level", "name": "Level"},
    {"edit": "create_object", "object": "ground", "name": "Ground", "parent": {"scene": "level"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ground", "key": "shape"}, "value": {"text": "box"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ground", "key": "body"}, "value": {"text": "static"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ground", "key": "position"}, "value": {"vector3": [0, -0.5, 0]}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ground", "key": "scale"}, "value": {"vector3": [80, 1, 80]}},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "level"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "body"}, "value": {"text": "kinematic"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "collider"}, "value": {"text": "capsule"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "position"}, "value": {"vector3": [0, 1.05, 20]}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": {"int": 1}},
    {"edit": "attach_behaviour", "object": "hero", "behaviour": "move", "kind": "character.move"}
  ],
  "tool": "tune_moves",
  "arguments": {"object": "hero", "settings": {"slide_boost": 1.6}},
  "expect": {"stops": "no parkour yet", "changes": false}
}
```
