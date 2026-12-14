# Edit in Aseprite

Select **Edit in Aseprite** on a picture in Assets. Draw in the linked document and save it with Ctrl+S or Cmd+S. Each changed PNG that Studio accepts updates the same asset. Undo in Studio reverses that game change.

- Keep every cell of a sprite sheet on one canvas. Only the first frame of an animation becomes the flat PNG. Layers, other frames and editable details stay in the local Aseprite file.
- **Save As** to another filename creates a separate copy. Save the original linked document to continue sending changes. Close Aseprite to end the session.
- The next session reopens the layered file if its version matches Studio. If the picture changed in Studio, a fresh document starts from that PNG. The older layered file stays beside it with `-previous-` in the filename.

## Avoid overwriting newer edits

Edit one picture in one window at a time. Avoid changing or scaling it in Studio while Aseprite has it open. An older window can overwrite newer changes. If Studio or another window changed the picture, stop saving the linked document. Use **Save As** to a different filename, close the session and reopen the current picture from Studio. Copy across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_aseprite",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
