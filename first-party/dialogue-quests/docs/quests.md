# Quests

Describe a quest in a few lines: its title, who hands it out, what they
say, and its steps, one a line, such as `talk keeper`,
`reach dock within 4`, `collect shell 3`, `deliver shell to chest`,
`defeat crab`, `defend gate 30` or `survive 60`, each with an optional
`: what the player is told`. Rewards are lines such as `coins.count +25`,
and **Then** chains a quest on to the one that follows it. The table
lists up to 64 quests with their givers, steps and following quests.

Use object ids in step lines, especially when names contain spaces.
A quest can have up to eight steps and six rewards. Counts are whole
numbers from 1 to 999, reach distances range from 0.5 to 100 metres,
and timers range from 1 to 3,600 seconds. Give the player the reward
component and numeric field before creating a reward. Create the final
quest in a chain first and work backwards with the same giver.

If the generated id is already used, choose a new quest id. Enter the
existing id exactly only to replace a kit quest's mission, dialogue and
progress definition. If the kit cannot identify all three parts, it
requires a different id. Preserve custom lines or state before editing.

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
    "says": "Made the quest Mara's Lamp (maras_lamp)",
    "changes": true,
    "game_has": "quest_maras_lamp"
  }
}
```
