# Battle screens

What the player sees over the battle: each army's strength at the top, a map
to look round with, a card for every regiment they lead, and the orders and
formations for the ones they picked. Every button works with a mouse, a
finger or a gamepad.

There are five looks: plain, pixel, storybook, sci-fi and cartoon. Pick one
and the view plays your own game with those screens on, through the player's
eyes. Click into it to pick a regiment and give it an order.

Choose what they hold: the map, a sign over each regiment, the buttons that
slow and stop the battle, and Begin battle.

The screens are one marked part of the game's HUD, between
`<!-- huge-battles:battle -->` and `<!-- /huge-battles:battle -->`. The
rest of the HUD stays as it is when you change or remove them. The colours,
corners and font are the variables that start with `--hb-`, so a game with
its own style can set those outside the marks and keep the rest.

When you rename an army, add a kind of soldier or move the armies here, the
screens follow and keep their look. If you change what's between the marks
by hand, it stays the way you left it until you put the screens in again.

The words need a font in the game. With none its screens draw no words at
all, so add any font first.

```cashel-call
{
  "space": "3d",
  "tool": "add_battle_screens",
  "arguments": {"look": "storybook", "show_signs": false},
  "expect": {"stops": "no battle yet"}
}
```
