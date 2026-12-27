# Edit in Maya

Choose **Edit in Maya** on a model in Assets or **Edit model in Maya** on an object. Maya opens the model under one linked group, named after the model with `_link` at the end.

1. Keep the model, its skeleton and any new parts you want to send inside the linked group. Keep reference objects outside it. You can rename the group. Duplicating it also duplicates its link and stops the export.
2. Each clip is a time slider bookmark. Add, rename or move bookmarks to change the clips. Frame 0 holds the rest pose the model is bound in.
3. Save the original working file with Ctrl+S or Cmd+S. The bridge sends the linked group back and says so in Maya's window. Studio says so if it couldn't take the model. Select whatever you like while working. Your selection does not change the export.
4. Inspect the result in Studio. Every object using the asset reflects the change. Undo in Studio reverses that game update. Close Maya to end the session, and close it before Studio. If you save after Studio has closed, use [Bring back from Maya](update.md).

**Save As** to another filename makes a separate copy. The next edit reopens the original working file while its Studio version matches, with your rig, constraints and layers as you left them. If the file no longer matches the model in Studio, or Studio refused its last save, the previous file is kept alongside the new one with `-previous-` in the filename. The textures for each opening are kept in the work folder's `pictures` folder.

The bridge reads each bone's place from its local transform at the rest frame and samples each clip on every frame, so IK and constraints move what is sent. To send them as plain keys on the bones, use [Bake animation in Maya](bake.md). Keep a skin's method on Classic Linear, the one GLB plays: the bridge reads a posed skin back to the pose it was bound in, whatever frame you save on. Maya features GLB has no place for, such as deformers other than a skin, may not transfer. The script nodes saved in your file do not run when the bridge opens it. Its expressions do, and an expression can run code, so only bring in rigs from people you trust.

A save sends the model's textures from wherever Maya reads them on this computer. When one comes from outside the bridge's own folders, Maya's window names the file, so check it is a picture you mean to put in your game. A texture on another computer stops the save from being sent: copy it to this computer first.

## Avoid overwriting newer edits

Edit one model in one window at a time. Avoid changing it in Studio while Maya has it open. If another Maya window saved the same file since this one opened it, the bridge stops this window's save and says so. If Studio changed the model, it refuses a save from the older window, says so and keeps the newer model. Use **Save As** to a different filename, close the session and reopen the current model from Studio. Bring across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_maya",
  "arguments": { "asset": "knight" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
