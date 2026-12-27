# Edit in Photoshop

Choose **Edit in Photoshop** on a picture in Assets. Photoshop opens the picture as a layered working file (a PSD). Paint, add layers and use any of Photoshop's tools, then save with Cmd+S. Each save sends a flat PNG of what shows to Studio, which updates the same asset. Undo in Studio reverses that game change.

- Hidden layers stay in the working file and are left out of the PNG. Blend modes, masks, adjustment layers and groups are sent as they look.
- Studio always gets an 8-bit RGB PNG, even when the working file uses 16 bits or another colour mode.
- **Save As** to another filename makes a separate copy, which is not sent, and ends the link. Choose **Edit in Photoshop** again to go back to the original working file and carry on sending changes.
- If Studio cannot take a save, such as a picture too big for Studio, Studio says why, not Photoshop. That save is not tried again: change the picture and save again. Your layered working file keeps your work either way.
- Closing the working file's window ends the link, and a save made just before closing still reaches Studio. If you quit Photoshop straight after a save, the next **Edit in Photoshop** on the picture sends that save and tells you so.
- The next session reopens the layered working file if its version matches Studio. If the picture changed in Studio, or Studio refused your last save, a fresh working file starts from Studio's PNG. The older one stays beside it with `-previous-` in its filename.

If Photoshop is already open, the picture opens in it as another document, and Photoshop comes to the front. Studio never clicks or types in Photoshop: it asks Photoshop through its own scripting, and watches the working file from outside Photoshop, so Photoshop stays free while you work.

## Avoid overwriting newer edits

Edit one picture in one window at a time. Avoid changing it with another tool in Studio while Photoshop has it open. If the picture changed in Studio while its working file is still open, a message says so and nothing new opens: save that file under another name if you want to keep it, close it, then choose **Edit in Photoshop** again. Copy across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_photoshop",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
