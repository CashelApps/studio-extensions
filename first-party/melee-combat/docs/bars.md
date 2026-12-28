# Bars on screen

Adds the player's health and stamina, the health of whoever they fight, and
a combo count to the game's HUD. Pick one of five looks to start from:
Plain, Pixel, Storybook, Sci-fi or Cartoon. **In the corner** puts your bars
low on the left and the rival's at the top in the middle. **Along the top**
puts one on each side, as a one-on-one fighting game does. Beside the
choices, a fight plays on a copy of your game with the bars on its screen.

Health that was just lost stays a moment before it runs down, and the bar
beats when little is left. The rival's bar shows while the player is locked
on to somebody or trading blows with them.

The bars are one block in `screens/hud.html`, between
`<!-- melee-combat:bars -->` and `<!-- /melee-combat:bars -->`. Pressing
again replaces that block and nothing else. Its colours, corners and font
are the `--mc-` variables at the top, so the game's own style can restyle
them. A HUD of your own can read the same numbers, from 0 to 1 and below 0
when there is nothing to show: `me.melee_fx.health`, `me.melee_fx.stamina`
and `me.melee_fx.rival`. `me.melee.combo` counts the hits.

```cashel-call
{
  "tool": "add_bars",
  "arguments": { "bars_look": "sci_fi", "bars_place": "versus" },
  "expect": { "changes": true, "says": "Added the fight bars" }
}
```
