# Battlefield

The Battlefield page shows your own game: the real armies on the real ground,
with every regiment in a list beside them. Look round it with the mouse, as
in any other view of the Studio.

Press **Give orders** in the view, then:

- **Click a regiment** to pick it. The list picks it too, and the panel under
  it shows its numbers.
- **Drag a regiment** to move it. Pick an army in the list first and a drag
  takes all of it.
- **Drag over open ground** to draw the picked regiment's new line. It stands
  along the line you drew, as wide as you drew it, looking at the enemy. A
  whole army turns with its new front in the same way.

Nothing you drag is in the game yet. **Make it in the game** keeps the
regiments where you put them, and **Put them back** lets the moves go. When you
have moved four or fewer, an arrow shows where each one came from.

Press **Play** in the view and both armies fight from where they stand now,
so you can see what a move did before you keep it.

With a regiment picked you can:

- change its kind, formation and number of soldiers;
- turn it left, right, round, or to face the enemy;
- copy it, or take it off the field;
- have it stand its ground, or come on later as reinforcements;
- give it the army's general.

Everything one press does is one Undo.

You can say which regiments in words as well. `red archers`, `army 2` and
`blue heavy cavalry` all work, and so does an object's id.

## Ground that matters

A regiment that starts on the high ground fights better, and one with its
side to a wall is hard to get at from there. For mud, fords, woods and roads,
put the **Battle ground** behaviour on an object in the middle of the patch:
it slows or speeds the regiments that cross it, and hides them from arrows.
Turn on **Names** and look **From above** to see a ring round each patch with
what it does. For a river, put several along it with their circles overlapping.

A script can take a patch out of the battle, a wood that burnt down or a
marsh that dried, and bring it back: send its object the event
`battle_ground_off` or `battle_ground_on`.

```cashel-call
{
  "space": "3d",
  "tool": "set_regiments",
  "arguments": {"action": "add", "army": 1, "kind": "archers", "formation": "loose", "count": 2, "facing": "north"},
  "expect": {"changes": true, "game_has": "cashel.huge_battles.regiment"}
}
```
