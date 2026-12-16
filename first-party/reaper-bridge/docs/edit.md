# Edit in REAPER

Select **Edit in REAPER** on a sound or music in Assets. REAPER opens a project with the sound on its own track. Change it however you like: cut, fade, add effects, record or add more tracks. Save the project with Ctrl+S or Cmd+S. Each save renders the project's master mix and sends it to Studio, which updates the same asset. Undo in Studio reverses that game change.

- A render you make yourself with File > Render, to the file the project already names, is sent to Studio the same way.
- The first time, the render covers the whole project at the sound's sample rate and channels. You can change those in File > Render. The bridge keeps the output a WAV of the master mix, rendered to the file Studio expects.
- **Save As** to another filename creates a separate copy. Saves to it stay in REAPER. Close REAPER to end the session.
- The next session reopens the same project if its version matches Studio. If the sound changed in Studio, a new project starts from Studio's copy. The older project stays beside it with `-previous-` in the filename.

## Avoid overwriting newer edits

Edit one sound in one REAPER window at a time. Avoid changing the sound in Studio while REAPER has it open. An older window can overwrite newer changes. If Studio or another window changed the sound, stop saving the linked project. Use **Save As** to a different filename, close REAPER and open the current sound again from Studio. Copy across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_reaper",
  "arguments": { "asset": "theme" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
