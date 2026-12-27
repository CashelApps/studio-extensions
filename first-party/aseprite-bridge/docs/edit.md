# Edit in Aseprite

Select **Edit in Aseprite** on a picture in Assets. Draw in the linked document and save it with Ctrl+S or Cmd+S. Each changed picture that Studio accepts updates the same asset. Undo in Studio reverses that game change.

- A picture cut into animation frames opens as its frames, each with its own time, with its tags and slices. Add, remove or retime frames and tags as you like. Each save sends the whole sheet with its frame data, and the game's animations follow it. While the frames stay as many and the same size, the sheet keeps the layout it came with, by rows or by columns; adding, removing or resizing frames lays it out again. A picture with one frame and no tags comes back as a flat PNG.
- If its frames can't all be the same size, it opens as one picture and says so. Saving then sends the picture only, and the game keeps the animations it had.
- **Save As** to another filename creates a separate copy. Save the original linked document to continue sending changes. Close the document or Aseprite to end the session.
- The next session reopens the layered file if its version matches Studio. If the picture changed in Studio, a fresh document starts from that picture. The older layered file stays beside it with `-previous-` in the filename.
- While the document is open, [Draw in Aseprite](draw.md) draws in this window instead of in the background. Each drawing is one step you can undo in Aseprite, and reaches the game when you save.

## Avoid overwriting newer edits

Edit one picture in one window at a time. If it is still open in another Aseprite window, the bridge says so and doesn't open it again.

Avoid changing or scaling the picture in Studio while Aseprite has it open. If you do, Studio refuses the next save from Aseprite, says so, and keeps the newer picture in the game. Your layered file is still saved. Close it and open the picture again from Studio: a fresh document starts, and the older one stays beside it with `-previous-` in the filename. Copy across the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_aseprite",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
