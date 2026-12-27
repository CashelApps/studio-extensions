# Rename bones in Maya

Choose **Rename bones in Maya** on a character. The bridge matches its bones to Cashel's standard skeleton, renames them in Maya in the background and sends the model back with every clip kept. Clips that name bones by the old names still play, since they move the same bones.

Cashel's standard skeleton uses the humanoid bone names of the open VRM 1.0 standard: `hips`, `spine`, `chest`, `upperChest`, `neck`, `head`, then `leftShoulder`, `leftUpperArm`, `leftLowerArm`, `leftHand`, `leftUpperLeg`, `leftLowerLeg`, `leftFoot`, `leftToes`, the fingers such as `leftIndexProximal`, and the same on the right.

The bridge reads the shape of the skeleton first. It finds the head, hands and feet by their names, puts the hips where the head's and feet's chains meet, reads each arm and leg along its chain and splits the spine where the arms hang. Twist, roll and end bones keep their names. Left and right come from the name, or from which side of the body the bone is on. Mixamo, Unreal, Character Creator and VRoid skeletons match without help.

- **Check** lists the matches and changes nothing. Try it first on an unfamiliar skeleton.
- **Names** gives your own map from each bone's name to a Cashel bone name, such as `{"Bip01 Pelvis": "hips"}`, instead of the match. Only the bones you list are renamed.

A bone that already has a Cashel name, but isn't that bone, gets `_old` added to its name.

```cashel-call
{
  "tool": "rename_bones",
  "arguments": { "asset": "knight", "check": true },
  "socket": "assistant.commands",
  "expect": { "says": "rename" }
}
```
