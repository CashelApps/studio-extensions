# Edit in Blender

Choose **Edit in Blender** on a model in Assets or **Edit model in Blender** on an object. Blender opens the model in a linked collection.

1. Keep the model, its rig and any new parts you want to send inside the linked collection. Keep reference meshes outside it. You can rename the collection. Duplicating it also duplicates its link and stops the export.
2. Save the original working file with Ctrl+S or Cmd+S. The bridge exports the linked collection as GLB. Select whatever you like while working. Your selection does not determine the export.
3. Inspect the result in Studio. Every object using the asset reflects the change. Undo in Studio reverses that game update. Close Blender to end the session, and close it before Studio. A save made after Studio has closed doesn't reach the game.

**Save As** to another filename makes a separate copy. If you open another file in the same window, its saves stay out of the game. Open the model's own file there again and its saves go to Studio once more. The next edit reopens the original working file while its Studio version matches. If the file no longer matches the model in Studio, or Studio refused its last save, the previous scene is kept alongside the new one with `-previous-` in the filename.

Notes the game keeps on objects, materials and clips, such as a clip's named moments, are custom properties in Blender and go back with the model. Your own custom properties go with it too. A clip's moments stay at the times they had, so check them in the game after you change a clip's timing.

Custom Blender features may not transfer through GLB. If the collection uses shape keys, the bridge leaves modifiers unapplied during export to preserve the keys. Check animation, surface shading and materials in the game. Embedded Python scripts do not run automatically when the bridge opens your file. Blender opens with your own settings, so the add-ons you have switched on load too.

## Avoid overwriting newer edits

Edit one model in one window at a time. If another Blender window saved the same file since this one opened it, the bridge keeps that window's file beside yours, with `-previous-` in its name, when you save. Avoid changing or reducing it in Studio while Blender has it open. If Studio or another window changed the model, Studio refuses a save from the older window and keeps the newer model. Use **Save As** to a different filename, close the session and reopen the current model from Studio. Bring across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_blender",
  "arguments": { "asset": "rock" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
