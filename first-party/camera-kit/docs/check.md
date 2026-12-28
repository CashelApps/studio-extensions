# Check

Press **Check cameras** to find what would keep a shot from showing: a target
that isn't in the game, two shots tied at the same priority, a rail or a
zone that doesn't work, or no director. The banner says whether the
cameras look right; the table lists each problem with how to fix it, top
to bottom. The count beside Check in the sidebar is how many there are.
The check changes nothing.

The tie check includes each shot's starting boost. A 2D game shares one
camera, so setting different player numbers cannot break a tie. Give the
shots different priorities or put one in a room's zone.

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
  "tool": "check_cameras",
  "socket": "palette",
  "expect": {
    "says": "take_plugin_parts",
    "changes": false
  }
}
```
