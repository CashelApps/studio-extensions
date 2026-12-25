# Diggable Worlds

Ground players dig, tunnel, blast and mine while they play, in 3D games,
worlds made of blocks and flat games. Lay it in layers with ore and caves,
choose what each ground is worth and which tool digs it, and add the player,
the shop and the digging screen, from nine ready-made worlds or your own.

Requires Studio tools 6, sockets 28 and game script API 238 or later. See
`NOTICE-cashel.diggable-worlds.txt` for credit and licence terms.

## What is in it

- `studio/popup.json`: the kit's popup. Start, Worlds, Layers and ore, and
  Land and caves make the place. Grounds and prices, Tools and bags, and
  Balance decide how it plays. Player and shop, On screen and Check finish
  it.
- `studio/set_up.luau`: a whole digging game in one change, from a world in
  `studio/presets.luau`.
- `studio/set_ground.luau`, `studio/shape_land.luau`,
  `studio/carve_caves.luau` and `studio/make_flat_mine.luau`: the ground.
- `studio/cut_open.luau`: the popup's live views, the open game's own land
  cut open on a copy with its layers and ore named. `studio/earth.luau` is
  the hills, caves and cover it shares with the tools that make them.
- `studio/read_ground.luau` and `studio/see_inside.luau`: the ground in
  words, as it was laid and as it is.
- `pictures/`: the nine worlds and six screens, taken in games this kit
  made.
- `studio/set_rules.luau`, `studio/balance.luau` and
  `studio/check_digging.luau`: prices, tools and bags, how long each takes
  to earn, and what to put right.
- `studio/make_digger.luau`, `studio/make_shop.luau`,
  `studio/make_charge.luau` and `studio/make_ore_rocks.luau`: who digs, who
  buys, blasting, and rocks to break.
- `studio/add_dig_hud.luau` and `studio/hud.luau`: the digging screen in six
  looks, as one marked block whose `--dw-` variables restyle it.
- `studio/world.luau`, `studio/build.luau`, `studio/figures.luau`,
  `studio/page.luau` and the rest of `studio/`: what the tools share.
- `game/core.luau`: the rules on their own: hardness, tools, bags, ore,
  prices and balance, as plain tables and numbers. It calls nothing of the
  game it runs in, so the tools and the game share one copy of them, and
  another engine could too.
- `game/digs.luau`, `game/blasts.luau` and `game/mines.luau`: the only parts
  that touch the game. The first holds what a digger points at, taking a bite,
  filling bags, shops and drawing the marks; the others hold blasting and flat
  mines.
- `game/digging.luau`: what other plugins and scripts call to count, give
  and take what players dig. `cashel-plugin.json` lists it with its events
  under `provides`.
- `game/digger`, `bag`, `depot`, `dig_site`, `charge`, `deposit` and
  `flat_mine`: the behaviours the tools put on a game's objects.
- `skills/diggable-worlds/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.

See [Getting started](docs/index.md) for examples.
