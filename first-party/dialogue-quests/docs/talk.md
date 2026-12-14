# Who talks

A table of up to 64 characters who talk, the node their conversation starts
at, its story, and whether it starts when the player presses Talk or
comes near. **Make them talk** starts a character's conversation at a
node of the game's stories; their Make them talk button in the Objects
tab does the same for the character it's on.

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
