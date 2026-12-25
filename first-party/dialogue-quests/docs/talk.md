# Who talks

Everyone who talks, up to 64 of them: the node their conversation starts
at, its story, and whether it starts when the player presses Talk or
comes near. Someone who only gives quests is here too, as their quests
are part of what they say. **Make them talk** starts a character's conversation at a
node of the game's stories; their Make them talk button in the Objects
tab does the same for the character it's on.

**Hear them** shows a copy of your game with the player beside the
character you named, who starts talking. Leave the name empty to hear the
first who talks in the game. Click in it to answer them.

The first conversation gives the game a Talk control if it has none, on a
key the game leaves free: E if it can, then F, T, G, R, X or C, with Enter
and a gamepad button beside it. The kit says which it took, and the
Controls tab changes it.

After importing the [Harbour example](import.md), choose `mara` as the
character and `Harbour` as the node. Choose **Presses Talk** and test
near Mara with the Talk control. If several objects have the same
display name, enter the exact object id. The following example checks
what happens when the named object is missing.

```cashel-call
{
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
    },
    {
      "edit": "create_object",
      "object": "mara",
      "name": "Mara",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "create_object",
      "object": "keeper",
      "name": "Lighthouse Keeper",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "create_object",
      "object": "dock",
      "name": "Dock",
      "parent": {
        "scene": "main"
      }
    }
  ],
  "tool": "give_talk",
  "arguments": {
    "talk_character": "nobody",
    "talk_node": "Leave"
  },
  "expect": {
    "stops": "no object called nobody"
  }
}
```
