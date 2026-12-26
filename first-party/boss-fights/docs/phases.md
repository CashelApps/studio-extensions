# Phases

A phase starts when the fighter's health falls to a share of the whole.
It roars, and from then on it can walk faster, hurt more, attack more
often, use other attacks and call helpers in.

- The view plays the fighter in the phase you have open, from its roar on,
  against a copy of your player. Under it stands how much of its health
  each phase lasts.
- **Roars for**: it stands still and can't be hurt meanwhile, so players
  see that something changed.
- **Calls in**: helpers who run in as the phase starts. They can call others
  in turn, but nobody who was called in calls the ones who called it back,
  and once 48 fighters are in play no more come, so a fight can always end.
- **Attacks it uses in this phase**: switch each on or off. An attack kept
  for the last phase is what players remember.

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
  "tool": "set_phase",
  "arguments": {
    "fighter": "warden",
    "phase": 2,
    "at_percent": 60,
    "call": "husk",
    "count": 2
  },
  "expect": {
    "changes": true,
    "game_has": "call = \"husk\""
  }
}
```
