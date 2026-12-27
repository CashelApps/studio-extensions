# Edit in REAPER

Select **Edit in REAPER** on a sound or music in Assets. REAPER opens a project with the sound on its own track. Change it however you like: cut, fade, add effects, record or add more tracks. Save the project with Ctrl+S or Cmd+S. Each save renders the project's master mix and sends it to Studio, which updates the same asset. Undo in Studio reverses that game change.

- Save, and give it a moment to send, before you close the project or REAPER. A save made as the project or REAPER closes, when REAPER asks whether to save, reaches the project file but not Studio. If only the project closed, the bridge tells you. Either way, it sends that save the next time you choose Edit in REAPER on the sound, as long as the sound hasn't changed in Studio since. If it has, the project with that save is kept with `-previous-` in its name, as below.
- A render you make yourself with File > Render, to the file the project already names, is sent to Studio the same way.
- If another program, such as a virus checker or a file sync app, holds the project so the bridge can't read it, the bridge says so and doesn't send that save. Close that program and save again.
- The first time, the render covers the whole project at the sound's sample rate. You can change the bounds, rate and channels in File > Render. The bridge keeps the output a WAV of the master mix, rendered to the file Studio expects, and leaves your other render settings as they are.
- Studio keeps what comes back the way the game keeps that asset: as REAPER rendered it for a sound kept as it is, and otherwise as the game's own smaller version.
- Keep Studio open while you work. A save made after Studio has closed stays in the project, and goes the next time you choose Edit in REAPER on the sound, as long as the sound hasn't changed in Studio since.
- **Save As** to another filename creates a separate copy. Saves to it stay in REAPER. The bridge tells you, and sets where it renders back to REAPER's usual folder, since Studio clears its own away once REAPER closes. Save the copy once more to keep that. Close REAPER to end the session.
- The next session reopens the same project if its version matches Studio. If the sound changed in Studio, a new project starts from Studio's copy. The older project stays beside it with `-previous-` in the filename. The bridge never deletes a project. It removes a copy of the sound only when no REAPER project in Studio's work folder uses it, so you can delete older projects you no longer want to free the space they take.
- REAPER projects can carry scripts and plugins' own settings. Only put a project in Studio's work folder if you trust where it came from.
- A project you saved with Save As in the work folder, where REAPER starts, or in a folder inside it, keeps every copy of the sound it uses. A project saved anywhere else, or deeper than that, doesn't, so when you save one there, turn on copying its media into the project's folder in REAPER's Save As window. Every copy is kept if a project there can't be read or is over 32 MB, if there are more than 1,024 projects or over 256 MB of them in all, or if the work folder or a folder inside it holds more than 65,536 files of any kind, such as REAPER's backups, or the work folder holds more than 65,536 folders.

## Avoid overwriting newer edits

Edit one sound in one REAPER window at a time. If it is still open in another REAPER window, the bridge says so and doesn't open it again.

Avoid changing the sound in Studio while REAPER has it open. If you do, Studio refuses the next save from REAPER, says so, and keeps the newer sound in the game. Your project is still saved. Close it and open the sound again from Studio: a new project starts, and the older one stays beside it with `-previous-` in the filename. Copy across the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_reaper",
  "arguments": { "asset": "theme" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
