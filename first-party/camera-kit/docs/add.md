# Add a shot

Pick the kind of shot from the list on the left: each says what it is
for. Then fill in what it follows or frames, its priority and how it
blends in, and press **Add shot**. The first shot also adds the director to
the game's camera. Choose a room object before adding a Room shot. A Rail
shot creates two posts by default. To use your own, ask the assistant
to follow the post ids in order. At least two must be different.

Until the game has taken the kit's game parts, the press says to take
them first and changes nothing:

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
  "tool": "add_camera_shot",
  "arguments": {
    "kind": "follow",
    "targets": "hero"
  },
  "socket": "palette",
  "expect": {
    "stops": "take_plugin_parts",
    "changes": false
  }
}
```
