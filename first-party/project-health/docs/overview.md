# Overview

The score out of 100 and its grade (Healthy, Good, Needs work or Unwell),
what was checked and how the score moved since the last check, and a
table with one row for each area: the game file, content, screens, the
world, tests, play, speed and looks. Press **Quick check** to read the
game in a moment, or **Full check** to play it too.

```cashel-call
{
  "space": "3d",
  "start": [
    {
      "edit": "create_scene",
      "scene": "yard",
      "name": "Yard"
    }
  ],
  "tool": "check_health",
  "arguments": {
    "depth": "quick"
  },
  "socket": "palette",
  "expect": {
    "says": "out of 100",
    "changes": false
  }
}
```
