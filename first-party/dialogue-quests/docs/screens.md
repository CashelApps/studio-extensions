# Screens

Adds a talk box, its choices and a quest tracker to the game's screen in
one of five looks. The game's own style can restyle them: they are one
marked block whose `--dq-` variables set their colours, corners and font.
Pressing again replaces the marked block, including any manual styling
inside it. Preserve custom changes before changing the look. If a
marker is missing or repeated, check `screens/hud.html` and restore
exactly one pair around the kit's block before pressing again.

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
    "says": "Added the talk box and its choices and the quest tracker",
    "changes": true,
    "game_has": "dialogue-quests:talk"
  }
}
```
