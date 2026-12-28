# Where it can go

Press **Map its moves** and the plugin finds every place the character can
stand near where it starts, and the move that gets it there. It uses the
moves it has now, with their own numbers, and changes nothing in the game.

It lays colours over the level itself, which you can turn and move closer to.
Each colour is a move, an arrow is the way into a place, and red is what it
can't get to, with how far off it is.

- **Make it** keeps the colours in the scene while you build. Delete the
  **Where it can go** object when you are done.
- **From the chosen object** starts somewhere else, such as a checkpoint.

**Just out of reach** lists the places it nearly gets to by the numbers they
have in the level, and what is missing: *0.4 m too high*, or *3 m too far*. **Make a way**
puts something there, sized for this character: a step, a ledge, a zipline, a
rail or a grapple point. Then the map is made again, so you can see it
worked.

The map is a guide. It plans one move at a time from standing places, so a
skilled player who chains moves gets further than it says. Playtest what
matters. A big level gets a coarser map: choose an object and map from there
to see more detail.

The three calls below start from a character without parkour, so each one
stops and names the tool to run first. After **Give parkour** the first
lists every place with the move that gets there.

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
    {"edit": "attach_behaviour", "object": "hero", "behaviour": "move", "kind": "character.move"},
    {"edit": "create_object", "object": "tower", "name": "Tower", "parent": {"scene": "level"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "shape"}, "value": {"text": "box"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "body"}, "value": {"text": "static"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "position"}, "value": {"vector3": [0, 3, -6]}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "scale"}, "value": {"vector3": [8, 6, 8]}}
  ],
  "tool": "map_moves",
  "arguments": {"object": "hero"},
  "socket": "palette",
  "expect": {"stops": "give_parkour", "changes": false}
}
```

Ask for a way up to a place it can't reach. `best` picks one its own moves
can use:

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
    {"edit": "attach_behaviour", "object": "hero", "behaviour": "move", "kind": "character.move"},
    {"edit": "create_object", "object": "tower", "name": "Tower", "parent": {"scene": "level"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "shape"}, "value": {"text": "box"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "body"}, "value": {"text": "static"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "position"}, "value": {"vector3": [0, 3, -6]}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "scale"}, "value": {"vector3": [8, 6, 8]}}
  ],
  "tool": "make_way",
  "arguments": {"object": "hero", "from": [0, 0, 2], "to": [0, 6, -4], "with": "best"},
  "expect": {"stops": "give_parkour", "changes": false}
}
```

The same colours as an object in the scene:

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
    {"edit": "attach_behaviour", "object": "hero", "behaviour": "move", "kind": "character.move"},
    {"edit": "create_object", "object": "tower", "name": "Tower", "parent": {"scene": "level"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "shape"}, "value": {"text": "box"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "body"}, "value": {"text": "static"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "position"}, "value": {"vector3": [0, 3, -6]}},
    {"edit": "set_setting", "target": {"on": "object", "object": "tower", "key": "scale"}, "value": {"vector3": [8, 6, 8]}}
  ],
  "tool": "show_reach",
  "arguments": {"object": "hero"},
  "expect": {"stops": "give_parkour", "changes": false}
}
```
