# Edit in LDtk

Select **Edit in LDtk** on a level in Assets. LDtk opens the project with its pictures beside it. Paint, place entities and save with Ctrl+S or Cmd+S. Each save that Studio accepts updates the same level: its tile maps, IntGrid collision, entities and start points. Undo in Studio reverses that change.

- Keep tileset pictures and separately saved levels inside the project's folder. Studio brings back the project, its level files and their pictures, at most 128 files and 64 MB, never a link.
- Save tileset pictures as PNG or JPEG files. Studio refuses any other kind.
- Studio reads projects and level files as a current LDtk saves them. It refuses a file that holds anything else, such as a key only an older LDtk writes, and says where in the file it is. Open the project in a current LDtk, save it again and bring it again.
- Name levels, worlds and layers with letters, digits and `_`, starting with a letter or `_`. LDtk names files after them, so Studio also refuses names that Windows keeps for devices, such as `CON`, `NUL` and `COM1`.
- An IntGrid layer can have at most 1,024 values.
- Each level of the project becomes a group of tile maps, laid out where the project's world places it. An IntGrid layer becomes collision, one hidden tile map for each value.
- An entity named or tagged `Start`, `Spawn`, `Player`, `PlayerStart`, `PlayerSpawn`, `SpawnPoint` or `StartPoint` (capitals, spaces and `_` don't matter) becomes a start point, as does one with a true Bool field of one of those names. A checkpoint or respawn entity is not a start point: name it something else, such as `Checkpoint`, and it comes in as a marker with its fields.
- An entity named or tagged `Solid`, `Collision`, `Collider`, `Wall` or `Blocked` becomes a solid box.
- **Save As** to another filename creates a separate project that Studio does not bring back. Close LDtk to end the session.
- A setting you changed on a level object in Studio stays as you left it when the same setting is unchanged in LDtk. An object you deleted in Studio stays deleted, and objects you added inside the level in Studio stay.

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
