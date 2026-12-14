# Overview

The Overview reads the game and changes nothing. It shows how many
stories, nodes, characters who talk and quests the game has. The tree
shows up to 20 files and 60 nodes per file. **To fix** shows up to 64
problems. The sidebar counts problems beyond the visible rows.
Check for missing start nodes, quests with no giver and missing screens.
Dynamic jumps can choose a target during play, so test the conversation
before deciding whether to remove a node.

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
  "tool": "story_map",
  "expect": {
    "says": "Nothing stops them working",
    "changes": false
  }
}
```
