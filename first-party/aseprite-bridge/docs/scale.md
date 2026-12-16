# Make bigger in Aseprite

Choose **Make bigger in Aseprite** on a PNG in Assets. The background tool uses nearest neighbour and reports the original and exported dimensions. Studio imports the result into the same asset, where Undo reverses the change.

Use a whole number from 2 to 8. The default doubles both sides. A 16 × 24 character at 4× becomes 64 × 96 pixels. A 4× enlargement takes 16 times the original pixel count.

The tool stops before resizing if the result exceeds 32,767 pixels on either side or 67,108,864 pixels in total. Try a smaller factor or split a large sheet. A sheet with frame data comes back with its frames, slices and points enlarged by the same factor, so its animations still line up. Studio may resize imports according to your picture settings, and refuses a sheet whose frames would no longer line up. Check the imported dimensions, tile spacing and animation after scaling.

```cashel-call
{
  "tool": "scale_pixel_art",
  "arguments": { "asset": "hero", "times": 4 },
  "socket": "assistant.commands",
  "expect": { "says": "pixels to" }
}
```
