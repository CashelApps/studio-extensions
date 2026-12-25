# Try it

Plays a quest without starting the game. You see what people say, what
the player can do now, what the journal has noted and what has changed.
Press a task to do it, or an answer to give it, and the quest goes on as
it would in the game.

- **What else could happen** holds the other things a game can do to a
  quest: time running out, or one of the ways it fails.
- **Step back** undoes one step, to try the other answer.
- **Start over** begins again. Under **What is so before the quest
  starts**, write what the player already has or did, a line each:
  `coins.count = 5`, `standing.mara = 20`, `facts.told_mara` or
  `quest the_dark_lamp done`.

It plays the drawing you have open, changes included, so you can try a
quest before putting it in the game. The assistant plays several ways at
once by giving a list of acts, such as `start`, `task.1` and `answer.2`.
A quest it can't find stops with what there is to try.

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
  "tool": "try_quest",
  "arguments": {
    "graph": "nothing_here",
    "acts": [
      "start"
    ]
  },
  "expect": {
    "stops": "nothing_here"
  }
}
```
