# Lines and points

Pick **Zipline**, **Rail** or **Grapple point** and click in the scene.

- A zipline or a rail goes from the first click to the second. Click more
  places for one that bends. **On posts** stands it on the ground, and **One
  way** lets riders go only from its start.
- A grapple point hangs where you click: under a roof, on a wall, on a lamp.
  Four to eight metres above the way a player should go works well.

**Use an object the game has** makes a line or a point of what is there
already, such as a power cable, a pipe, a kerb or a crane's hook. It
changes nothing about how that object looks or blocks. The line runs along the
object's longest side, for as long as its shapes are. A model that stops
nothing, such as a cable made to look at, gets its length written into the
behaviour, from the size of the model.

The lists below show every line and point in the game, with how long each
line is and how fast it carries.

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
  "tool": "add_line",
  "arguments": {"kind": "zipline", "from": [0, 8, -10], "to": [0, 3, 10]},
  "socket": "palette",
  "expect": {"says": "zipline", "changes": true}
}
```

Points can go at several places at once:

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
  "tool": "add_point",
  "arguments": {"at": [[0, 6, -4], [0, 7, -14]]},
  "expect": {"says": "grapple point", "changes": true}
}
```

A point hung on an object that moves goes with it. One made by hand needs a
body to go where its holder is: set Body to static and turn on Sensor, so
that nothing bumps into it.
