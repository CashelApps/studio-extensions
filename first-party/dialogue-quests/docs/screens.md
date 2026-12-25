# Screens

What the player sees of a story: a talk box with its choices, a tracker
with each quest's step, counts and time, a banner as a quest starts, ends
or fails, markers over what a quest asks for and over everyone with one to
give, and a journal.

The marker over someone with a quest shows the key that talks to them.
Players pick an answer with its number, a click, the arrow keys and Enter,
or a gamepad's d-pad and A button. They can still walk away: only those
keys belong to the answers, and only while there is something to answer.
J or a gamepad's View button opens the journal.

The journal lists every quest the player took, under way, finished and
failed. Each has its notes so far, the answers the player gave and what
to do now. Its People page shows how everyone feels about the player.
Only what the player has seen is there, so it gives nothing away.

Pick one of seven looks, plain, minimal, fantasy, storybook, pixel,
sci-fi or cartoon, and which parts to show. The view beside them is a
copy of your own game, seen as a player sees it, with someone asking for
an answer, a quest under way or the journal in the look you picked. It
uses a quest of yours when the game has one and a stranger's when it
hasn't. Click in it to play. **Put them in the game** adds what you see,
and pressing it again changes them.

Each look is drawn for fonts of the open font library. The kit names any
the game hasn't got. If the words don't show, or show in a plain font, add
those in the Screens tab.

The colours, corners and fonts are the `--dq-` variables in the game's
theme, so changing them there restyles every part at once. Ones you give
again below the kit's block are your game's own: they stay over any look
you pick, and the page says so. The kit writes between its own marks and
leaves the rest of the game's screens alone. If a mark is missing or there twice, it stops and says so.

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
  "tool": "add_screens",
  "arguments": {
    "screens_look": "storybook"
  },
  "expect": {
    "says": "Added the talk box and its choices, the quest tracker, the markers over people and places and the journal, in the storybook look",
    "changes": true,
    "game_has": "dialogue-quests:talk"
  }
}
```

The view runs `show_play`, which only ever changes the copy:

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
  "tool": "show_play",
  "arguments": {
    "what": "look",
    "trial": true,
    "screens_look": "storybook",
    "look_shows": "journal"
  },
  "expect": {
    "says": "storybook",
    "changes": true,
    "game_has": "A Helping Hand"
  }
}
```
