# Cut frames in Krita

Ask the assistant to take single frames out of a sprite sheet, for an icon, a portrait or a pose of its own. It makes a copy of the sheet for each frame first, then this background tool cuts each frame into its copy. The sheet stays as it is, and all the copies change in one undoable change.

- `asset` is the sheet and `assets` the copies to fill, up to 31. `frames` gives the frame for each, in the same order, counted from 0. Without it the first frames are used.
- The tool cuts by the frames the game has for the sheet. If it has none, or you want another cut, give `columns` and `rows`, with `margin` for the empty pixels round the whole sheet and `spacing` for those between frames. The sheet has to divide evenly.
- Each frame keeps its own pixels, with nothing drawn at another size.

```cashel-call
{
  "tool": "cut_frames",
  "arguments": { "asset": "coins", "assets": ["coin_icon", "gem_icon"], "frames": [0, 5] },
  "socket": "assistant.commands",
  "expect": { "says": "is frame" }
}
```
