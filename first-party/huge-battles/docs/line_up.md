# Line up

Puts a whole army in order in one go, where its front stands now. Pick the
army and a line-up, and the view shows your own soldiers standing in it on
your own ground:

| Line-up | What it is good for |
| --- | --- |
| Battle line | Foot in front, shooters behind, riders on both wings. A good start. |
| Two lines | Half the foot waits behind, ready to fill a hole. |
| Checkerboard | Gaps in the first line that the second one fills. |
| Strong centre | The best foot deep in the middle, to break through. |
| Strong wing | One heavy wing leads and the other hangs back. |
| Crescent | The wings lean forward, to close round the enemy. |
| Marching column | One behind the other, for an army on the road. |

The gap is how far its front stands from the enemy's. Archers need about
90 metres to do anything before the lines meet. **As it stands now** keeps
every regiment's place in the army and changes only the gap.

Nothing in the game moves until you press **Make it in the game**, and one
Undo puts the army back. To move one regiment, drag it on the
[Battlefield](field.md).

```cashel-call
{
  "space": "3d",
  "tool": "arrange_army",
  "arguments": {"army": 1, "style": "crescent", "gap": 60},
  "expect": {"stops": "no battle yet"}
}
```
