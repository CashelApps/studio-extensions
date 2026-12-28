# Guide

1. **Pick a fight** on [New fight](new.md). Each is set for your player's
   speed and health.
2. **Change how it feels** on [Attacks](attacks.md), and watch
   it land in your own game as you do.
3. **See that it is fair** on [Check](check.md), and let it mend what
   isn't.
4. **See how hard it is** on [Practice](practice.md).
5. **Play it.** Walk into the arena.

What makes a fight good:

- **A boss never waits for its turn, everybody else does.** More turns
  make a group harder than more health does.
- **Give each attack its own answer.** A ring is safe close by, a line is
  stepped aside from, a slow turn lets the player get behind it. Four
  attacks with four answers beat ten that are all walked away from.
- **Rest is the reward.** Whoever reads the attack gets the time after it
  to hit back.
- **Keep something for the last phase.** A new attack and a roar at half
  health make a fight people talk about.

The assistant opens any page for the person with one call, which changes
nothing in the game:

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
    },
    {
      "edit": "replace_module",
      "module": "encounters",
      "language": "luau",
      "source": "return {\n\tbook = 1,\n\tfighters = {\n\t\twarden = {\n\t\t\tname = \"The Warden\", role = \"boss\", health = 300,\n\t\t\tphases = { { name = \"Calm\" }, { name = \"Furious\", at = 0.5, speed = 1.3 } },\n\t\t\tattacks = {\n\t\t\t\t{ id = \"slam\", name = \"Slam\", shape = \"circle\", at = \"ahead\", radius = 2.6, far = 5, warn = 0.4 },\n\t\t\t\t{ id = \"charge\", name = \"Charge\", shape = \"line\", at = \"ahead\", length = 11, width = 2, near = 4, far = 11, warn = 1.2 },\n\t\t\t},\n\t\t},\n\t\thusk = { name = \"Husk\", role = \"helper\", health = 20, attacks = { { id = \"snap\", name = \"Snap\", radius = 1.6, far = 1.5, warn = 0.9 } } },\n\t},\n\tfights = {\n\t\tgate = { name = \"The gate\", waves = { { { fighter = \"warden\", count = 1 } } } },\n\t},\n}\n"
    }
  ],
  "tool": "open_part",
  "arguments": {
    "page": "attacks",
    "fighter": "warden",
    "attack": "charge"
  },
  "expect": {
    "changes": false
  }
}
```
