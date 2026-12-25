# Roll, dash and flow

What keeps a run going between the other moves. The page shows a copy of your
character doing the roll or the dash, live.

- **Landing roll**: a long fall turns into a roll that keeps its speed.
  **From** is how far it must fall. Without a roll, a long fall costs it its
  speed.
- **Dash**: a short burst on the dash key, on the ground or once in the air.
  It is off in the arcade and realistic styles. Turn it on here, and the
  character gets a key for it.
- **Flow**: different moves one after another make the whole run faster, up
  to **Flow speed**. The same move again straight after itself adds nothing,
  and it fades a few seconds after the last one.
- **Speed lost** is how fast the speed a move won wears off on the ground.
  Turn it down for a fast game where momentum is everything.

The parkour plugin has no damage of its own. A game that hurts a character
for falling can look at the `roll` event first: see
[For scripts](for-scripts.md).
