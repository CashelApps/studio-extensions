# Check

Lists what would stop the battle, or spoil it, with what to do about each:

- no Battle in the game, or more than one;
- everybody on the same side, so there is no enemy;
- a kind of soldier or a formation the army book doesn't know;
- a player who leads an army with no regiments, or one the computer leads
  too;
- armies that all hold, so they may never meet;
- regiments that start inside each other;
- more soldiers drawn than most computers need;
- battle screens in a game with no font, which would show no words;
- an online battle too big for every player's computer to work out.

The page looks again by itself when the game changes. The same check runs
when you press Play and when you publish. A game with no battle in it
passes.

```cashel-call
{
  "space": "3d",
  "tool": "read_battle",
  "arguments": {},
  "expect": {"says": "no battle yet", "changes": false}
}
```
