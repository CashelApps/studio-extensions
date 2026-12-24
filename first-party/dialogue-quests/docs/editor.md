# Quest editor

A quest as a drawing you read from left to right: each box is a step, and
the wires say what happens next. Give each quest a canvas of its own.

- **Start**: how a player gets the quest. Someone offers it in
  conversation, it begins as the player comes near something, it begins
  by itself, or the game asks for it. Its conditions can ask for another
  quest first.
- **Objective**: something to do, with up to four tasks, all of them or
  any one. A time limit can send a slow player another way.
- **Choice**: someone asks the player something. Each answer has a reply,
  what it changes and what it needs, and leads its own way. An answer the
  player can't give yet shows greyed out.
- **Whichever first**: several things that could happen, such as beating
  the collector or walking away. The first decides.
- **Check**: looks at what the player did before and picks a way. The
  player doesn't see it.
- **Consequence**: changes something, or writes a journal note, and goes
  straight on.
- **Ending**: one way it finishes, done or failed, with its rewards.

**Check it** marks a step that would leave a player stuck and lists the
endings with the shortest way to each. **Try it** plays the drawing. **Put
it in the game** checks it once more, then writes the mission, what
everyone says and the screens. Nothing in the game changes before that.

The assistant can open a drawing for you, as here.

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
  "tool": "draw_quest",
  "arguments": {
    "new_title": "Lights on the Hill",
    "new_who": "mara",
    "new_shape": "choice"
  },
  "expect": {
    "says": "Lights on the Hill",
    "changes": false
  }
}
```
