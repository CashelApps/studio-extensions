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

`check_quest` is **Check it** for the assistant. Here the game has a small
quest, The Night Boat.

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
      "object": "dock",
      "name": "Dock",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_dialogue",
      "dialogue": "quest_the_night_boat",
      "text": "//! {\"graph\":\"the_night_boat\",\"kit\":2,\"number\":1,\"quest\":{\"about\":\"A boat is due at the dock after dark.\",\"again\":\"after_fail\",\"fails\":[],\"format\":1,\"hints\":true,\"id\":\"the_night_boat\",\"start\":{\"accepted\":[],\"by\":\"talk\",\"declined\":[],\"later\":[],\"needs\":[],\"no\":\"Not tonight.\",\"offer\":[{\"says\":\"A boat is due tonight. Will you meet it?\",\"who\":\"mara\"}],\"waiting\":[],\"who\":\"mara\",\"yes\":\"I'll go.\"},\"steps\":[{\"any\":false,\"id\":\"wait\",\"kind\":\"objective\",\"lines\":[],\"next\":\"met\",\"tasks\":[{\"do\":\"reach\",\"object\":\"dock\",\"says\":\"Go to the dock\",\"within\":4}],\"title\":\"Meet the boat\"},{\"changes\":[],\"id\":\"met\",\"kind\":\"ending\",\"lines\":[{\"says\":\"You found it. Thank you.\",\"who\":\"mara\"}],\"outcome\":\"passed\",\"title\":\"The boat is in\"}],\"title\":\"The Night Boat\",\"together\":false}}\ntitle: q_the_night_boat_offer\n---\nMara: A boat is due tonight. Will you meet it?\n===\n"
    }
  ],
  "tool": "check_quest",
  "arguments": {
    "graph": "The Night Boat"
  },
  "expect": {
    "says": "Nothing stops The Night Boat",
    "changes": false
  }
}
```

`build_quest` is **Put it in the game**.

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
      "object": "dock",
      "name": "Dock",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_dialogue",
      "dialogue": "quest_the_night_boat",
      "text": "//! {\"graph\":\"the_night_boat\",\"kit\":2,\"number\":1,\"quest\":{\"about\":\"A boat is due at the dock after dark.\",\"again\":\"after_fail\",\"fails\":[],\"format\":1,\"hints\":true,\"id\":\"the_night_boat\",\"start\":{\"accepted\":[],\"by\":\"talk\",\"declined\":[],\"later\":[],\"needs\":[],\"no\":\"Not tonight.\",\"offer\":[{\"says\":\"A boat is due tonight. Will you meet it?\",\"who\":\"mara\"}],\"waiting\":[],\"who\":\"mara\",\"yes\":\"I'll go.\"},\"steps\":[{\"any\":false,\"id\":\"wait\",\"kind\":\"objective\",\"lines\":[],\"next\":\"met\",\"tasks\":[{\"do\":\"reach\",\"object\":\"dock\",\"says\":\"Go to the dock\",\"within\":4}],\"title\":\"Meet the boat\"},{\"changes\":[],\"id\":\"met\",\"kind\":\"ending\",\"lines\":[{\"says\":\"You found it. Thank you.\",\"who\":\"mara\"}],\"outcome\":\"passed\",\"title\":\"The boat is in\"}],\"title\":\"The Night Boat\",\"together\":false}}\ntitle: q_the_night_boat_offer\n---\nMara: A boat is due tonight. Will you meet it?\n===\n"
    }
  ],
  "tool": "build_quest",
  "arguments": {
    "graph": "The Night Boat"
  },
  "expect": {
    "says": "The Night Boat (the_night_boat) is in the game",
    "changes": true,
    "game_has": "the_night_boat"
  }
}
```
