# New battle

Pick a ready-made battle and the view shows it standing on your own game's
ground. Press **Play** in the view to watch how it goes, then **Make it in
the game**. One Undo takes it out again. You get the regiments, the battle's rules, a camera and
controls to lead with, and the battle's screens.

| Battle | What happens |
| --- | --- |
| Field battle | Two even armies of every arm meet in the open. |
| The charge | Riders against a wall of spears: go round it or break on it. |
| Last stand | A few of the best hold on while wave after wave comes at them. |
| Against the horde | Good soldiers and guns against a tide that never runs. |
| Shot and smoke | Volleys, big guns, and a charge once the line is thin. |
| Ambush | A column on the road, and an enemy who closes in on it. |
| Four armies | Everybody against everybody. |
| The great battle | Over 4,000 soldiers, two to each figure. |

## Armies in your own words

Write each army as a list, with commas between its regiments:

`3 spearmen, 2 archers loose, heavy cavalry of 60 wedge, militia after 90, swordsmen general`

- A number in front is how many regiments of that kind.
- `of 60` is how many soldiers are in each. Leave it out for the usual number.
- A formation's name (`wedge`, `loose`, `square`) is how they stand.
- `after 90` has them come to the field 90 seconds into the battle.
- `general` puts the army's general with them.

Then say how each army lines up, who leads it, and which side it is on.
Two armies on one side fight together, so three against one is a battle too.

In a 3D game the battle stands on the ground of the scene that is open, at
the middle of it unless you name an object to fight round. In a 2D game the
same battle is seen from above.

```cashel-call
{
  "space": "3d",
  "tool": "set_up_battle",
  "arguments": {"army_1": "3 spearmen, 2 archers loose, heavy cavalry wedge, swordsmen general", "army_2": "4 swordsmen, 2 crossbowmen, light cavalry, heavy infantry general", "name_1": "House Arlen", "plan_2": "advance"},
  "expect": {"says": "House Arlen", "changes": true, "game_has": "cashel.huge_battles.regiment"}
}
```
