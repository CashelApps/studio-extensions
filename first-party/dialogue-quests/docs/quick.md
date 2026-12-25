# Quick quest

A short quest with one ending, from a few lines. Write its steps one a
line, in order, with a colon before what the player is told:

    collect oil 2: Find two cans of lamp oil
    deliver oil 2 to keeper
    talk mara

Rewards are lines too: `coins.count +10` adds to something the player
carries, `standing.mara +5` makes Mara like them more, `facts.lamp_lit`
is remembered for later quests, and `pack.oil_can +2` hands over an item.

The giver's words are made from what the quest is about, unless you write
them. **Only after the quest** makes it wait for another one. It opens in
the [Quest editor](editor.md) like any other quest, where you can add a
choice or a second ending.

Use an object's id when several share a name. To replace a quest, give
its exact id: a title that would make an id already in use stops with
that id instead.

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
  "tool": "make_quest",
  "arguments": {
    "quest_title": "Mara's Lamp",
    "quest_giver": "mara",
    "quest_says": "The harbour lamp is out.",
    "quest_steps": "talk keeper: Ask the keeper for oil\nreach dock within 4"
  },
  "expect": {
    "says": "Mara's Lamp (maras_lamp) is in the game: 2 steps and 1 ending",
    "changes": true,
    "game_has": "maras_lamp"
  }
}
```
