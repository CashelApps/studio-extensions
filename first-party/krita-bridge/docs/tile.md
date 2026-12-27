# Make a tile in Krita

Choose **Make a tile in Krita** on a texture in Assets. The background tool makes it repeat with no seam: it lays the picture over a copy of itself moved by half, and fades it out towards its edges, sideways and then up and down. The copy's edges were the middle of the picture, so they already meet. The size stays the same. Studio imports the result into the same asset, where Undo reverses the change.

- `blend` is how much of the picture fades at each edge, from 0.02 to 0.5 of its width and height, 0.25 by default. A larger blend hides a bigger difference in light from one side to the other. A smaller one keeps more of the picture as it was.
- It suits textures with no clear pattern, such as stone, grass, soil, bark and cloth. Bricks, planks or anything with straight lines will show ghosts where the two copies overlap, so paint those edges in [Edit in Krita](edit.md), where **View > Wrap Around Mode** shows the picture repeating as you paint.
- A picture with see-through parts is refused, and so is one under 8 pixels on a side.
- The tool reports how far apart the opposite edges were before and after, out of 255. A low number means they meet.
- Do one kind of map at a time. Make a colour texture's tile first, then make its normal map from the result with [the filter tool](filter.md), so the two line up.

```cashel-call
{
  "tool": "make_tile",
  "arguments": { "asset": "stone_floor", "blend": 0.3 },
  "socket": "assistant.commands",
  "expect": { "says": "now repeats" }
}
```
