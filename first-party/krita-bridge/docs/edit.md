# Edit in Krita

Select **Edit in Krita** on a picture, sprite sheet or tile set in Assets. Krita opens it as a PNG file. Paint on it, then save with Ctrl+S or Cmd+S. Krita may ask for its PNG options: keep them as they are and choose OK. Each save updates the same asset. Undo in Studio reverses that game change.

- A PNG file is flat, so Krita merges your layers into it when you save. To keep layers, also use **File > Save As** to save a Krita file (`.kra`) in a folder of your own: the folder Studio opens the picture in is only for this edit, and Studio may remove it once Krita closes. When you want to send that work to the game, open the picture with Edit in Krita again, paste the finished picture in and save.
- Changing the size of a sprite sheet or tile set moves its frames. Keep its size, or tell the assistant how the new one is cut.
- To draw frames on Krita's timeline, save a Krita file of your own and use [Animation to sheet](animation.md).
- **Save As** makes a separate copy, and saves to it stay out of the game. Pick a folder of your own for it.
- Close Krita before you close Studio. A save made after Studio has closed doesn't reach the game.

## Avoid overwriting newer edits

Edit a picture in one place at a time. If the picture changed in Studio while Krita had it open, Studio says so and doesn't take the older version. Before you close Krita, use **Save As** in a folder of your own to keep yours: some versions of Studio remove a save they refused. Then open the picture again from Studio and copy across the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_krita",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
