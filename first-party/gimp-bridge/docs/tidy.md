# Cut out in GIMP

Choose **Cut out in GIMP** on a picture in Assets, or type `/gimp-cut-out` to the assistant, to make the picture's plain background see-through and trim the empty edges. GIMP works in the background. Studio brings the result back to the same asset, where Undo reverses the change.

The assistant can also choose each step itself. GIMP does them in this order:

1. **Transparent** makes part of the picture see-through. **background** clears the area joined to the corners that matches the top-left colour, so a character drawn on a white sheet keeps the white of its eyes. It suits a picture with a plain background round its edges. A colour such as `#ff00ff` clears that colour everywhere instead. **Tolerance**, from 0 to 100, also clears colours close to it. Start at 0 and raise it a little at a time.
2. **Trim** cuts away see-through edges, leaving the smallest picture that holds everything you can see. The picture's centre moves, so check where it sits in the game.
3. **Colours** cuts the picture to at most 2 to 256 colours, with a palette GIMP makes for it. Partly see-through pixels become fully see-through or solid. **Dither** mixes pixels to fake the missing colours. Leave it off for pixel art.

If there is nothing to do, such as a background that is already see-through, the picture stays as it is. The result comes back as an 8-bit PNG.

If the assistant turns only **Trim** off and chooses nothing else, the tool clears the background and keeps the edges. A setting left at its default, such as a tolerance of 0, counts as not chosen.

```cashel-call
{
  "tool": "tidy_picture",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "see-through" }
}
```

```cashel-call
{
  "tool": "tidy_picture",
  "arguments": { "asset": "hero", "transparent": "#ff00ff", "colours": 16 },
  "expect": { "says": "colours" }
}
```
