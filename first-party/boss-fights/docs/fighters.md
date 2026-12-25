# Fighters

Everybody who can be in a fight. Each has a sheet of its own that every
body fighting as it shares, so a change here changes them all.

- The view is the fighter in your own game, coming at a copy of your
  player who stands still. The orange ring is how near it keeps to them
  and the blue one where it waits its turn.
- **How far away it uses each attack**: from how far it can start each
  one. At a distance no attack covers it can only walk.
- **Role**: a **boss** has the big bar and never waits. An **elite** has a
  small bar and takes turns. A **soldier** takes turns up close, a
  **shooter** has turns of its own from far off, and a **helper** is
  called in by somebody else.
- **Health**, **Walks at**, **Turns at** and **Notices from** are what they
  say. A slow turn lets the player get behind it.
- **Points to break it**: every hit wears its stance down by what it
  took. Once that many points are gone, it drops its attack and stands
  helpless for a moment. 0 means it never breaks.
- **Copied from**: the hidden object that waves and calls copy. The tools
  make a plain one for you.

A fighter the tools make has a plain body until you give it a model or a
picture. The Check page then takes the plain body away for you, and stands
the model on its own feet. What a fighter holds, such as its sword, leaves
with it once it is beaten and comes back with it when the fight starts
over.

**Place one** stands another one in the scene. With an object chosen,
place_fighter makes that object fight instead: your own model, with its
own animations.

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
  "tool": "set_fighter",
  "arguments": {
    "fighter": "warden",
    "health": 450,
    "stance": 80
  },
  "expect": {
    "changes": true,
    "game_has": "stance = 80"
  }
}
```

A new archer, from the ready-made one:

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
  "tool": "set_fighter",
  "arguments": {
    "new": true,
    "from": "archer",
    "name": "Wall archer"
  },
  "expect": {
    "changes": true,
    "game_has": "role = \"shooter\""
  }
}
```

Making an object that is in the scene fight as the Warden:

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
    },
    {
      "edit": "create_object",
      "object": "statue",
      "name": "Statue",
      "parent": {
        "scene": "main"
      }
    }
  ],
  "tool": "place_fighter",
  "arguments": {
    "fighter": "warden",
    "object": "statue"
  },
  "expect": {
    "changes": true,
    "says": "Statue",
    "game_has": "cashel.boss_fights.fighter"
  }
}
```
