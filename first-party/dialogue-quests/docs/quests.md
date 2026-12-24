# Quests

Every quest, with who gives it, how many steps, choices and endings it
has, and where it stands: in the game, only drawn, changed since it was
put in, or stopped by something, which it names.

- **New quest** starts one in the [Quest editor](editor.md) from a shape.
  A job is something to do and an ending. A choice ends in an answer that
  leads to one of two endings. A chase is two things that could happen,
  and whichever comes first decides.
- **Edit** opens a quest in the editor, and **Try it** plays it.
- **Put it in the game** appears on a quest that is drawn and not in the
  game yet, or that was changed since.
- **Take out** removes the quest, what everyone says in it and
  players' progress in it. Its drawing stays, and one Undo brings
  everything back.
- **Copy the game's quests** gives them as text, to paste into another
  game under **Quests from another game**. A pasted quest this game
  already has stays as it is, unless **Replace quests with the same id**
  is on.

A game can hold up to 40 quests, and players can have several under way
at once. The assistant writes a whole quest in one go with `write_quest`,
as below. [How it works](help.md) lists the words for tasks, conditions
and changes.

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
  "tool": "write_quest",
  "arguments": {
    "quest": {
      "title": "The Dark Lamp",
      "about": "The harbour lamp is out, and a ship is due.",
      "start": {
        "who": "mara",
        "offer": [
          "The lamp is out and a ship is due.",
          "Will you find the keeper?"
        ],
        "yes": "I'll find him.",
        "no": "Not tonight.",
        "waiting": "Hurry, before the ship comes."
      },
      "steps": [
        {
          "id": "ask",
          "title": "Find the keeper",
          "tasks": [
            "talk keeper: Ask the keeper about the lamp"
          ],
          "lines": [
            "keeper: I let it go out. I was asleep."
          ],
          "note": "The keeper fell asleep."
        },
        {
          "id": "decide",
          "kind": "choice",
          "who": "keeper",
          "asks": "Will you tell Mara?",
          "title": "Decide what to say",
          "options": [
            {
              "words": "I won't say a word.",
              "reply": "Thank you.",
              "changes": [
                "standing.keeper +20"
              ],
              "next": "covered"
            },
            {
              "words": "She has to know.",
              "reply": "Then I'm done here.",
              "changes": [
                "standing.keeper -20",
                "facts.told_mara"
              ],
              "next": "told"
            }
          ]
        },
        {
          "id": "covered",
          "kind": "ending",
          "title": "The lamp is lit",
          "lines": [
            "mara: It's lit again. I wonder what happened."
          ]
        },
        {
          "id": "told",
          "kind": "ending",
          "title": "Mara knows",
          "lines": [
            "mara: Asleep! Thank you for telling me."
          ],
          "changes": [
            "standing.mara +20"
          ]
        }
      ]
    }
  },
  "expect": {
    "says": "The Dark Lamp",
    "changes": true,
    "game_has": "the_dark_lamp"
  }
}
```

`list_quests` reads this page for the assistant, here in a game with one
small quest.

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
  "tool": "list_quests",
  "expect": {
    "says": "The Night Boat (the_night_boat)",
    "changes": false
  }
}
```

`copy_quests` is **Copy the game's quests**. Name one to copy only that.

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
  "tool": "copy_quests",
  "arguments": {
    "quest": "The Night Boat"
  },
  "expect": {
    "says": "The Night Boat as data",
    "changes": false
  }
}
```

`remove_quest` is **Take out**. It keeps the drawing unless `drawing` is on.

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
    },
    {
      "edit": "set_mission",
      "mission": "the_night_boat",
      "definition": {
        "title": "The Night Boat",
        "steps": [
          {
            "id": "wait",
            "says": "Go to the dock",
            "goals": [
              {
                "goal": "reach",
                "object": "dock",
                "within": 4
              }
            ]
          }
        ]
      }
    }
  ],
  "tool": "remove_quest",
  "arguments": {
    "quest": "The Night Boat"
  },
  "expect": {
    "says": "The Night Boat is out of the game",
    "changes": true
  }
}
```
