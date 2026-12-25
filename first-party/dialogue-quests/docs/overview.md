# Overview

Every conversation in the game, not only the kit's: its stories, the
nodes in each, who starts at them, and the quests. It reads the game and
changes nothing.

**To fix** lists up to 64 things that would stop a story or quest
working, such as a character who starts at a node that isn't there, a
quest whose giver was deleted, or a game with no talk box. The count
beside the page's name shows how many there are.

The tree shows up to 20 stories and 60 nodes in each. Dynamic jumps can
pick their node during play, so test the conversation before removing a
node nothing seems to reach.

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
