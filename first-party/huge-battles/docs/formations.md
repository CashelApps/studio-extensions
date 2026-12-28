# Formations

| Formation | What it does |
| --- | --- |
| Line | Wide and shallow. Every file fights. |
| Deep | Half as wide, twice as deep. Hard to break through. |
| Column | Narrow and quick. For marching, not fighting. |
| Square | Faces every way. Cavalry can't find a flank. |
| Wedge | Drives a charge through a line. |
| Loose | Half the shots miss. Weak hand to hand. |
| Shield wall | Slow and locked together. Shrugs off arrows. |
| Ring | A last stand round the banner. |

Pick a formation on the page and the view shows it on a regiment of your own
game. Click another regiment to try it there. **Make it in the game** keeps
it.

A regiment takes a moment to change, and is weak while it does. So a player
who forms square with the riders already on them has left it too late.

## Your own formation

Give it a name, the one it starts from, and what differs:

- `wide`: files for each rank, so 6 is a long line and 0.3 a column;
- `spread`: how far apart soldiers stand, times their usual spacing;
- `speed` and `turn`: how fast it moves and wheels, times the usual;
- `front`: added to defence from the front;
- `sides`: how much a flank attack hurts it, where 0 has no flank;
- `press`: how hard it charges, and `hold` how well it stops a charge;
- `cover`: how many shots find it, times the usual;
- `shape`: block, hollow, wedge, ring or scatter.

```cashel-call
{
  "space": "3d",
  "tool": "make_soldiers",
  "arguments": {"what": "formation", "name": "phalanx", "like": "line", "stats": "wide 1.2, front 20, sides 1.4, speed 0.6"},
  "expect": {"says": "halanx", "changes": true, "game_has": "phalanx"}
}
```
