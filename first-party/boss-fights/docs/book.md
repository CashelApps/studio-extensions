# The encounter book

Every fight, fighter, attack and phase of a game is in one module called
`encounters`. It is a plain table, so it can be read, compared, copied to
another game and edited by hand. The window and the tools write it for
you and keep every value you set by hand. They write the file anew when
they change something, so notes you add to it don't stay.

```lua
return {
	book = 1,
	fighters = {
		warden = {
			name = "The Warden", role = "boss", health = 300, object = "warden-copy",
			phases = { { name = "Calm" }, { name = "Furious", at = 0.5, speed = 1.3 } },
			attacks = {
				{ id = "slam", name = "Slam", shape = "circle", at = "ahead", radius = 2.6, far = 5, warn = 1 },
			},
		},
	},
	fights = {
		gate = { name = "The gate", turns = 1, waves = { { { fighter = "warden", count = 1 } } } },
	},
}
```

What isn't written has its usual value. Distances are in metres, times in
seconds, angles in degrees, and `at` in a phase is a share of the
fighter's health. A book holds 24 fighters of 12 attacks and 6 phases
each, and 24 fights of 8 waves each.

The assistant reads it with `read_fights`, which gives the book, the
player it is checked for and what the check found, and writes several
fights and fighters in one change with `write_fights`:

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
  "tool": "read_fights",
  "arguments": {
    "fight": "gate"
  },
  "expect": {
    "changes": false,
    "says": "The gate"
  }
}
```

A small fight, written whole:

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
    }
  ],
  "tool": "write_fights",
  "arguments": {
    "fighters": [
      {
        "id": "wolf",
        "name": "Wolf",
        "role": "soldier",
        "health": 30,
        "body": "critter",
        "attacks": [
          {
            "id": "bite",
            "name": "Bite",
            "shape": "cone",
            "at": "ahead",
            "radius": 2,
            "angle": 80,
            "far": 1.8,
            "warn": 0.7,
            "damage": 8
          }
        ]
      }
    ],
    "fights": [
      {
        "id": "pack",
        "name": "The pack",
        "turns": 2,
        "waves": [
          [
            {
              "fighter": "wolf",
              "count": 3
            }
          ]
        ]
      }
    ]
  },
  "expect": {
    "changes": true,
    "game_has": "wolf = {"
  }
}
```
