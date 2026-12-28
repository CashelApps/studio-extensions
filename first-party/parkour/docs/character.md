# Character

Pick a style and the player's character has parkour. To give it to someone
else, choose them first, in the list at the top or in the scene.

- **Arcade** is quick and generous. It has every move but the dash, and a
  rope that pulls.
- **Realistic** is heavier and lower, with no rope, rails or dash.
- **Cartoon** is fast and bouncy, with long wall runs and a dash.

The style is a starting point: every number of it can change, on its move's
page or in [Tuning](tuning.md). Switching style later keeps the numbers you
set yourself.

The character needs a way to walk first. If it has none, the page says so
and adds it with one press. If a move has no key, it says that too.

A game that takes many short steps a second leaves its scripts little time in
each one, and online they get less. When parkour wouldn't fit, giving it to
the character also raises **Call share** on the World, and
the page says so if you make the steps shorter later.

A character that already climbs, as the one in the third-person start does,
goes on climbing ladders and the walls marked for it. Ledges are parkour's
from then on: it vaults them and runs up to the high ones, where it used to
pull itself up or hang. To have its own way with ledges back, set **Highest
climb** and **Hangs from ledges** on its Character movement.

The moves are for level ground. On a round planet, where everything falls
towards one point, the character walks, runs and jumps as it would without
them, and the page says so.

**What it can do now** gives the size of each move in metres, for this
character with its own height, speed and jump: how high it vaults, how wide
a gap it clears, how far its rope goes. Build gaps and walls to those
numbers. The switches beside them turn single moves on and off.

```text
Give the player parkour in the cartoon style, without the grapple.
```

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
  "tool": "give_parkour",
  "arguments": {"object": "hero", "style": "cartoon", "without": ["grapple"]},
  "socket": "palette",
  "expect": {"says": "in the cartoon style now", "changes": true, "game_has": "cashel.parkour.runner"}
}
```

Undo takes it all back in one step. Ask what a character can do at any time:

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
  "tool": "list_parkour",
  "socket": "assistant.commands",
  "expect": {"says": "No character has parkour yet", "changes": false}
}
```
