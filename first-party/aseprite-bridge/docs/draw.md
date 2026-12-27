# Draw in Aseprite

The assistant uses **Draw in Aseprite** to draw pixel art and animate it from words: a palette of one-letter colours, then rows of letters for each frame, with frame times and tags.

```json
{
  "asset": "slime",
  "palette": { "k": "#1a1c2c", "g": "#38b764", "l": "#a7f070" },
  "frames": [
    { "frame": 1, "x": 2, "y": 3, "rows": ["..kkkk..", ".kggggk.", "kgllggk.", "kggggggk", ".kkkkkk."], "duration": 150 },
    { "frame": 2, "x": 2, "y": 4, "rows": [".kkkkkk.", "kgllgggk", "kggggggk", ".kkkkkk."], "duration": 150 }
  ],
  "tags": [ { "name": "idle", "from": 1, "to": 2, "direction": "pingpong" } ]
}
```

- In rows, each letter is a pixel in its palette colour, `.` clears a pixel and a space leaves it as it is. Colours are `#rrggbb`, or `#rrggbbaa` with transparency.
- Frames are counted from 1, as Aseprite shows them. A frame past the last adds empty frames up to it. `duration` sets how long a frame shows, in milliseconds.
- A tag names a run of frames as an animation the game plays by name. It plays `forward`, `reverse`, `pingpong` or `pingpong_reverse`, and `repeat` says how many times (0, the default, plays for ever). A tag replaces one of the same name.
- What you keep past the picture's edges on a layer stays there. Frames linked to each other in Aseprite share one picture, so drawing on one changes them all, as it does by hand: unlink them first to draw them apart.
- A picture with indexed colours keeps its palette: draw with colours already in it. A greyscale picture takes greys.

When the picture is open with [Edit in Aseprite](edit.md), the drawing appears in that window on the layer you have chosen, as one step you can undo there, and reaches the game when you save. With `"save": true` it is saved there at once; the assistant asks you first. If that window isn't answering, for example while it shows a question, nothing is drawn and the tool says so. With no window open, it is drawn in the background on the game's copy and comes back to the same asset, where Undo in Studio reverses it.

The window draws only drawings Studio started for that picture. It refuses one, and says why, when its picture was saved as a copy somewhere else, or when `save` is on and the picture has changes you haven't saved: save or undo them there first, or draw without `save`.

Nothing changes when a row runs past the picture's edge, a colour isn't in an indexed picture's palette, or a tag ends past the last frame: the tool says why. At most 64 colours, 256 drawings of up to 256 rows of 256 letters, 262,144 letters in all, 1,024 frames and 64 tags, and the frames drawn on may hold 67,108,864 pixels in all. A picture with several frames comes back as one sheet no larger than the game keeps it (2,048 pixels a side, or the picture's most size), so use fewer or smaller frames when they don't fit.

```cashel-call
{
  "tool": "draw_in_aseprite",
  "arguments": {
    "asset": "hero",
    "palette": { "k": "#000000" },
    "frames": [ { "rows": ["k"] } ]
  },
  "socket": "assistant.commands",
  "expect": { "says": "drew on 1 frame" }
}
```
