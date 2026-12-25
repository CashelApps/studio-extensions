# Armies

Each army's strength is at the top: how many regiments and soldiers it has,
what it is worth, and its share of the field. Below is every regiment in a
table, with buttons to copy or remove it.

## Lining an army up

The **Line up** page puts a whole army in order where its front stands now.
Pick a line-up and the view shows the army in it, with an arrow from where
each regiment stands today:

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
90 metres to do anything before the lines meet.

```cashel-call
{
  "space": "3d",
  "tool": "arrange_army",
  "arguments": {"army": 1, "style": "crescent", "gap": 60},
  "expect": {"stops": "no battle yet"}
}
```
