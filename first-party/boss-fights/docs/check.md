# Check

The check plays every attack on paper against the player your game has:
how fast they walk, how much health they have, and the quarter of a second
or so anybody needs to see a warning.

- **Fix this**: nobody could get out of it, or it takes all their health at
  once.
- **Look at this**: something doesn't work as meant, such as a fight with
  nobody in it, a phase that never starts, a wave with no body to copy,
  a crown that would hang in the air once its owner is beaten, or a boss
  bar in a game that has no font to write names with.
- **Tip**: it would be a better fight with a small change.

**Show** opens the page where it is, and **Fix it** changes the number for
you and says what it did. **Fix it all** fixes everything that has a fix
and leaves the tips to you.

The same check runs in the Studio's own list of problems after each
change, and once more before the game is published.

The Warden's slam in this book warns for only 0.4 seconds:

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
  "tool": "fix_fights",
  "arguments": {
    "fighter": "warden",
    "attack": "slam"
  },
  "expect": {
    "changes": true
  }
}
```

What the page lists:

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
  "tool": "check_view",
  "expect": {
    "changes": false
  }
}
```
