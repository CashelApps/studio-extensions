# New fight

Pick one of nine fights on the left. The right side shows it standing in
a copy of your scene, who is in it, and how hard it is for the player
your game has.

| Fight | What it is |
| --- | --- |
| Guardian | Slow and heavy, with a shockwave that is safe up close and guards at half health. |
| Beast | Fast and wild. It bites in twos, pounces from afar and gets quicker as it is hurt. |
| Caster | Keeps away and fills the ground with fire. |
| Engine | Never moves. Spokes, rings and slow shots make patterns to walk through. |
| Duelist | One against one: chains of three, a long rest after, and a stance that breaks. |
| Summoner | Weak alone and never alone. More of her brood come at every third of her health. |
| Two at once | A quick one and a heavy one who take turns, each with a bar. |
| Patrol | Three soldiers and an archer who step in one at a time, then a second group. |
| Swarm | Many small fighters in four waves, and a big one at the end. |

- **How hard**: Gentle, Fair or Hard. The fight's damage and health are
  set for your player's own speed and health, and an attack they could
  never get out of is given a longer warning.
- **More choices**: its name and size, whether it gets an arena, walls
  and a boss bar, and how they look.
- Click on the ground in the preview to put the fight there.
- **Make this fight** puts it in the game in one change. A player with no
  health is given some, so the fight can hurt them.

The bodies are plain shapes made to be swapped. Select one in the scene
and give it your own model or picture, or make an object of yours fight
with [Place one](fighters.md).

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
  "tool": "make_fight",
  "arguments": {
    "recipe": "guardian",
    "difficulty": "fair"
  },
  "expect": {
    "changes": true,
    "says": "The Gatekeeper",
    "game_has": "cashel.boss_fights.arena"
  }
}
```

The page's own facts come from a tool too, so the assistant can read what
each ready-made fight holds before it picks one:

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
  "tool": "new_fight",
  "expect": {
    "changes": false
  }
}
```

Getting the game ready on its own adds the parts and no fight:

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
  "tool": "get_ready",
  "expect": {
    "changes": true,
    "game_has": "contract-encounter-1"
  }
}
```
