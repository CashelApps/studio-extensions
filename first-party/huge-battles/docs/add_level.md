# Add a level

A new level starts from one you have. It copies the ground and everything on
it into a scene of its own, so nothing you change in one level touches
another. Then choose:

- **What it is called.** The player reads this name when the level begins.
- **Who fights it:** the same armies, a ready battle, or your own in plain
  words, as on [New battle](new.md).
- **Where it is fought:** click the ground in the view, and turn the field to
  come at it from another side.
- **When it comes:** first, after the one it is copied from, or last.

The view shows the new level before it is in your game. **Make it in the
game** adds it, and one Undo takes it out. Then tune it on
[Levels](levels.md), so it is as hard as its place in the game asks for.

```cashel-call
{
  "space": "3d",
  "tool": "add_level",
  "arguments": {"name": "The ford", "army_1": "3 spearmen, 2 archers", "army_2": "4 militia, 2 skirmishers", "turn": 90},
  "expect": {"stops": "no battle yet"}
}
```
