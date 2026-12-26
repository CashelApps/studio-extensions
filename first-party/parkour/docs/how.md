# How it works

A player keeps the controls they have. The moves come from what the
character meets while it runs, so there is little to learn:

| To | Do this |
| --- | --- |
| Vault or climb onto something | Run into it |
| Run along a wall | Jump at it from the side |
| Run up a wall | Jump straight at it |
| Leave a wall, a line or a rail | Jump |
| Slide | Crouch while running |
| Ride a zipline | Jump near it |
| Grind a rail | Land on it |
| Grapple | Aim, and hold the grapple key |

## Building a level for it

1. Look at **What it can do now** on [Character](character.md), and size
   gaps and walls by it.
2. Build a stretch and open [Where it can go](map.md). The red places are out
   of reach.
3. Press **Make a way** on one, or move things yourself and map it again.
4. Give a wall or a floor the **Parkour surface** behaviour to rule a move
   out there, or to make a floor slippery.

Three things make a level good to run through. Give each move a landing long
enough to see the next one from. Offer a fast way for a skilled player beside
a safe one. Put a rail or a grapple point where you want people to look.

## Try it

**Build a practice course** makes one object in front of the character, with
one place for each move it has. Delete it when you are done. After changing a
move's numbers, make it again so it fits.

To see one move again and again, open its page. The assistant can put the same
thing in the level: a copy of the character that does one move over and over,
beside the wall, block or line it needs. It makes a good trainer at the start
of a level:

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
  "tool": "show_move",
  "arguments": {"object": "hero", "move": "wall_run", "style": "cartoon"},
  "expect": {"says": "Jump beside a wall", "changes": true, "game_has": "cashel.parkour.practice"}
}
```

This call starts from a character without parkour, so it stops and names the
tool to run first:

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
  "tool": "practice_course",
  "arguments": {"object": "hero", "at": [0, 0, 16], "facing": 0},
  "socket": "palette",
  "expect": {"stops": "give_parkour", "changes": false}
}
```

## A crowd, or anyone nobody plays

Give parkour to the people of a town, an animal or an enemy, and move them
as you always do: with their own behaviours, or a script's
`game.walk_toward`. They go over a low wall in their way, and one that has
come to a stop at a wall it can climb climbs it. Up to six of them do a move
at a time, and the rest wait their turn. To keep one on its feet, use
`parkour.hold(character, true)`, which [For scripts](for-scripts.md) shows.

## What it costs

One player on the practice course takes about a fiftieth of a millisecond of
each game step, and one that stands still takes less. That leaves room for
eight players in an online game, where each step may have to run again. The
rules look round 60 times a second, however fast the game steps, and a crowd
takes turns to look for things to vault. Up to 14 characters are posed at a
time, players first.
