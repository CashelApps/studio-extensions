# Edit in GIMP

Choose **Edit in GIMP** on a picture in Assets. GIMP opens the picture in a new window of its own, as a working file. Paint, add layers and use any of GIMP's tools, then save with Ctrl+S or Cmd+S. Each save sends a flat PNG of what shows to Studio, which updates the same asset. Undo in Studio reverses that game change.

- Hidden layers stay in the working file and are left out of the PNG. Layer modes, masks and groups are sent as they look.
- Studio always gets an 8-bit PNG, even when the working file uses a higher bit depth. It has no Exif, XMP, IPTC, thumbnail, comment or time. A colour profile is kept or left out as your GIMP's preferences say.
- If GIMP offers **File > Overwrite** with the picture's name, that also sends what shows to Studio.
- **Save As** to another filename makes a separate copy, and GIMP tells you so. Save the original working file again to carry on sending changes.
- Closing the picture's window ends the link, and a save made just before closing still reaches Studio. Give it a second after your last save before you quit GIMP. If you quit too soon, the next **Edit in GIMP** on the picture sends that save.
- The next session reopens the layered working file if its version matches Studio. If the picture changed in Studio, a fresh working file starts from that PNG. The older one stays beside it with `-previous-` in its filename.

Studio starts a separate GIMP for this, even if GIMP is already open. Its window works like any other GIMP window.

## Avoid overwriting newer edits

Edit one picture in one window at a time. Avoid changing it with another tool in Studio while GIMP has it open. An older window can overwrite newer changes. If Studio or another window changed the picture, stop saving the working file. Use **Save As** to a different filename, close the window and reopen the current picture from Studio. Copy across only the edits you want to keep.

```cashel-call
{
  "tool": "edit_in_gimp",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
