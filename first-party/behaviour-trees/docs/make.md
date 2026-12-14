# Make an enemy

The left side lists the ready-made brains: Guard, Patroller, Hunter,
Ranged, Coward, Critter, Turret, Swarm and Boss. Each line says how it
thinks. The right side says which object gets it:

- Leave **Which object** empty to make a new enemy beside the first player.
- Type an object's id to give that object the brain instead.
- **Tune it** sets how fast it moves, how far it sees and how much it
  hurts. 0 keeps the brain's own numbers. A positive speed sets run
  speed to 1.5 times the walking speed, up to 100.

Press **Make**. The banner under it says what was made, and **See its
tree** opens the brain's tree on [Write a tree](tree.md).
Save any draft tree first. Making a recipe fills the editor with that
recipe. To customize a new enemy, enter the id from the banner in
**Which object** before giving it the edited tree.

The same press, as the assistant makes it. A game that hasn't taken the
plugin's parts yet is told to take them first, and nothing changes:

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    }
  ],
  "tool": "make_enemy",
  "arguments": {
    "recipe": "guard"
  },
  "expect": {
    "stops": "Take the Behaviour trees plugin's parts"
  }
}
```
