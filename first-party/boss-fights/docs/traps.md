# Traps

A trap warns, strikes and rests over and over, with the same warnings as
a boss. Players who learned to read one can read the other.

- Start from **Spikes**, **Flames**, **Beam**, **Pulse**, **Cross** or
  **Mine**, and change anything.
- The strip shows one round: yellow while it warns, red as it strikes,
  green while it rests.
- **How many in a row** makes several at once that take turns, so there is
  always a way through.
- **Goes off**: over and over, when somebody comes near, or when a script
  says so.
- **Hurts**: players, other teams or everyone. A trap that hurts everyone
  can be used against the boss.

Click on the ground to put it there. Traps in the scene are listed under
the preview: press one to change it.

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
      "value": {
        "int": 1
      }
    }
  ],
  "tool": "make_trap",
  "arguments": {
    "from": "spikes",
    "count": 3,
    "x": 4,
    "y": 0
  },
  "expect": {
    "changes": true,
    "says": "3",
    "game_has": "cashel.boss_fights.mark"
  }
}
```

What the page shows about the trap that is picked:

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
      "value": {
        "int": 1
      }
    }
  ],
  "tool": "trap_view",
  "expect": {
    "changes": false
  }
}
```
