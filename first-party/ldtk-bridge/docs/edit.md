# Edit in LDtk

Select **Edit in LDtk** on a level in Assets. LDtk opens the project with its pictures beside it. Paint, place entities and save with Ctrl+S or Cmd+S. Each save that Studio accepts updates the same level: its tile maps, IntGrid collision, entities and start points. Undo in Studio reverses that change.

- Keep tileset pictures and separately saved levels inside the project's folder. Studio brings back the project, its level files and their pictures, at most 128 files and 64 MB, never a link.
- Each level of the project becomes a group of tile maps, laid out where the project's world places it. An IntGrid layer becomes collision, one hidden tile map for each value. Name an entity `Spawn`, `Start` or `PlayerStart` for a start point.
- **Save As** to another filename creates a separate project that Studio does not bring back. Close LDtk to end the session.
- A setting you changed on a level object in Studio stays as you left it when the same setting is unchanged in LDtk. An object you deleted in Studio stays deleted.

## Avoid overwriting newer edits

Edit one level in one window at a time. If the level changed in Studio while LDtk has it open, Studio refuses the next save and says so. Close LDtk and open the level again from Studio.

```cashel-call
{
  "tool": "edit_in_ldtk",
  "arguments": { "asset": "level" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
