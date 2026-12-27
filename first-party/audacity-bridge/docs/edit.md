# Edit in Audacity

Select **Edit in Audacity** on a sound or music in Assets. Audacity opens it on its own track. Change it however you like, then export it over the file it came from. Studio sees the new file and updates the same asset. Undo in Studio reverses that game change.

1. Choose **File > Export Audio** and pick your computer rather than the cloud.
2. Keep the format as WAV, and choose the file Studio gave Audacity. Studio's answer names its full path, since Audacity's export window often starts in another folder.
3. Say yes to replacing the file. You can export as often as you like while the project is open.

If you turned on Audacity 3's scripting, [Bring back from Audacity](bring-back.md) does all this in one step.

- **Save Project** keeps your tracks and effects in an Audacity project of your own. Save it in a folder of your own: Studio may remove the folder it gave Audacity once Audacity closes. Saving a project doesn't change the game: export to do that.
- Audacity opens one copy at a time. If it is open already, the sound opens in a new window of it.
- Keep Studio open while you work. An export made after Studio has closed doesn't reach the game.

## Avoid overwriting newer edits

Edit a sound in one place at a time. If the sound changed in Studio while Audacity had it open, Studio says so and doesn't take the older version. Before you close Audacity, save your project or export the sound in a folder of your own: some versions of Studio remove an export they refused. Open the sound again from Studio and copy across the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_audacity",
  "arguments": { "asset": "theme" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
