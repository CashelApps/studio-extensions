# Battlefield

The map shows the field from above, north up, like counters on a table. Each
card is a regiment: a counter in its army's colour, in the shape of its
formation and turned the way it faces, with the sign of its kind of soldier.
Long empty stretches of field are drawn short, so no card hides another.

Drag a card to move one regiment, or an army's frame to move all of it, then
press **Move them in the game**. Press a card to see that regiment closely,
or pick several to change them together.

If the map is empty but the game has a battle, press **Draw the map**. When
you change the battle in the scene, the planner says so and offers to draw it
again.

With regiments picked you can:

- change their kind, formation and number of soldiers;
- turn them left, right, round, or to face the enemy;
- copy them, or take them off the field;
- have them stand their ground, or come on later as reinforcements;
- give them the army's general.

Everything one press does is one Undo.

You can say which regiments in words as well. `red archers`, `army 2` and
`blue heavy cavalry` all work, and so does an object's id.

```cashel-call
{
  "space": "3d",
  "tool": "set_regiments",
  "arguments": {"action": "add", "army": 1, "kind": "archers", "formation": "loose", "count": 2, "facing": "north"},
  "expect": {"changes": true, "game_has": "cashel.huge_battles.regiment"}
}
```
