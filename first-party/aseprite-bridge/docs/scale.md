# Make bigger in Aseprite

Choose **Make bigger in Aseprite** on a PNG in Assets. The background tool uses nearest neighbour and reports the original and exported dimensions. Studio imports the result into the same asset, where Undo reverses the change.

Use a whole number from 2 to 8. The default doubles both sides. A 16 × 24 character at 4× becomes 64 × 96 pixels. A 4× enlargement takes 16 times the original pixel count.

The tool stops before resizing if the result is larger than the game keeps the picture: 2,048 pixels a side, or the most size you set for its pictures when that is smaller. Try a smaller factor or split a large sheet. A sheet with frame data comes back with its frames, slices and points enlarged by the same factor, so its animations still line up. Studio refuses a sheet whose frames would no longer line up. Check the imported dimensions, tile spacing and animation after scaling.

```cashel-call
{
  "tool": "scale_pixel_art",
  "arguments": { "asset": "hero", "times": 4 },
  "socket": "assistant.commands",
  "expect": { "says": "pixels to" }
}
```
