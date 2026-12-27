# Edit in MagicaVoxel

Select **Edit in MagicaVoxel** on a model in Assets. MagicaVoxel opens on the model's `.vox` file. Edit it and save with Ctrl+S or Cmd+S. Each save Studio accepts updates the same asset. Undo in Studio reverses that game change.

- Only a model that came in as a MagicaVoxel file can be opened. A model that came in as a GLB or OBJ cannot be turned back into voxels, so Studio refuses it and says why.
- Open one model at a time. Studio keeps watching for saves until you close MagicaVoxel or Studio.
- Close MagicaVoxel before you close Studio. A save made after Studio has closed doesn't reach the game, and Studio may remove it later.
- **Save As** makes a separate file. Studio does not bring it back. Pick a folder of your own for it: the folder Studio opened the model in is only for this edit. Save the original file to keep sending changes.
- The next edit opens the file from your last accepted save.

## Avoid overwriting newer edits

Edit one model in one window at a time. Avoid changing the model in Studio while MagicaVoxel has it open. If Studio or another window changed the model, the next save from the older window is refused and the game is left as it is. A model that is too large, or that Studio can't read, is refused too. Before you close MagicaVoxel, save your work with **Save As** in a folder of your own: some versions of Studio remove a save they refused. Then import that file or open the current model again from Studio.

```cashel-call
{
  "tool": "edit_in_magicavoxel",
  "arguments": { "asset": "crate" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
