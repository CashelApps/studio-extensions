# Place by hand

Drag regiments in the scene itself, over the ground they will fight on. This
is the page for a battle that has to fit a hill, a bridge or a town.

- Drag a regiment to move it. It keeps to the ground.
- Turn it with the ring round it. The arrow is the way it looks.

A regiment that starts on the high ground fights better, and one with its
side to a wall is hard to get at from there. For mud, fords, woods
and roads, put the **Battle ground** behaviour on an object in the middle of
the patch: it slows or speeds the regiments that cross it, and hides them
from arrows.
For a river, put several along it with their circles overlapping.

A script can take a patch out of the battle, a wood that burnt down or a
marsh that dried, and bring it back: send its object the event
`battle_ground_off` or `battle_ground_on`.
