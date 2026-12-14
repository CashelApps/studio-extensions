# Shots

A table of every shot in the game, highest priority first: how it sits
(follow, framed, group, rail or stay), what it follows, its priority,
its zone and whether it starts on. The count beside Shots in the sidebar
is how many there are. With none yet, **Add a shot** opens
[Add a shot](add.md). The popup shows up to 64 rows. The assistant's
list includes every shot, sorted by priority and then object id.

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
    }
  ],
  "tool": "list_camera_shots",
  "socket": "palette",
  "expect": {
    "says": "take_plugin_parts",
    "changes": false
  }
}
```
