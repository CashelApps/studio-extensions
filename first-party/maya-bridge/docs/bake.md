# Bake animation in Maya

Choose **Bake animation in Maya** on an animated model. Maya bakes every clip into plain keys on the bones in the background, and the result replaces the same Studio asset in one undoable change.

When your kept Maya file from [Edit in Maya](edit.md) is still of the model Studio has, the bake starts from it. IK handles, constraints and expressions in your rig are then baked into the bones, and the game gets the motion they make. Your Maya file is left as it was, with its rig. The next **Edit in Maya** starts from the baked model and keeps your rigged file beside it with `-previous-` in its name.

Each clip is baked over its own bookmark with Maya's Bake Simulation, an Euler filter smooths the turns, and keys that sit on the line between their neighbours are left out. **Frame rate** moves every clip to a new rate, such as 30 or 60 frames a second, keeping its length in seconds.

The bridge reports the clips and how many keys they kept.

```cashel-call
{
  "tool": "bake_animation",
  "arguments": { "asset": "knight", "fps": 30 },
  "socket": "assistant.commands",
  "expect": { "says": "Baked" }
}
```
