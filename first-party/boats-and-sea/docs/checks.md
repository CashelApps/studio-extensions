# Checks

What would stop a boat being sailed, each with a button that mends it:

- The game has no water, or a boat lies ashore or aground.
- A design's words don't read, or a boat no longer matches its design.
- The game lacks a control the helm answers to.
- Nobody plays, or a player can't crew a boat.
- A race or a skipper looks for a buoy or a boat that was renamed or
  taken away.
- A boat you modelled yourself has a [Hull](scripts.md) with nowhere to
  keep the water that comes aboard, so holes would never sink it.
- Your scripts copy a boat that **Boats to come** doesn't name, so the
  copies would sail as plain blocks.

**Fix all** mends everything it can in one change with one Undo. Some
findings are only ideas, such as weather that never changes, and you can
leave those.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "sea", "name": "Sea"}
  ],
  "tool": "fix_boats",
  "expect": {"says": "Added a sea", "changes": true}
}
```

Add just the water. It lies a metre under the player's feet unless you
give its level, so the land stays dry:

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "sea", "name": "Sea"}
  ],
  "tool": "add_sea",
  "arguments": {"level": -2},
  "expect": {"changes": true, "game_has": "ocean"}
}
```
