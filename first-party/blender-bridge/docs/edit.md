# Edit in Blender

Choose **Edit in Blender** on a model in Assets or **Edit model in Blender** on an object. Blender opens the model in a linked collection.

1. Keep the model, its rig and any new parts you want to send inside the linked collection. Keep reference meshes outside it. You can rename the collection. Duplicating it also duplicates its link and stops the export.
2. Save the original working file with Ctrl+S or Cmd+S. The bridge exports the linked collection as GLB. Select whatever you like while working. Your selection does not determine the export.
3. Inspect the result in Studio. Every object using the asset reflects the change. Undo in Studio reverses that game update. Close Blender to end the session.

**Save As** to another filename makes a separate copy. The next edit reopens the original working file while its Studio version matches. If Studio has a newer model, the previous scene is kept alongside the new one with `-previous-` in the filename.

Custom Blender features may not transfer through GLB. If the collection uses shape keys, the bridge leaves modifiers unapplied during export to preserve the keys. Check animation, surface shading and materials in the game. Embedded Python scripts do not run automatically when the bridge opens your file.

## Avoid overwriting newer edits

Edit one model in one window at a time. Avoid changing or reducing it in Studio while Blender has it open. An older window can overwrite newer changes. If Studio or another window changed the model, stop saving the linked file. Use **Save As** to a different filename, close the session and reopen the current model from Studio. Bring across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_blender",
  "arguments": { "asset": "rock" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
