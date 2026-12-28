# Make your own

The settings on the left, folded into three groups, start as the last
look you pressed:

- **Light**: how many bands of light, how soft their edges are, the
  shade's colour, the rim light and the shine.
- **Lines**: ink lines and their width, darkness, fold lines and fade,
  the ink's colour, and the engine's outlines.
- **Colour**: colour steps and how rich the colours are, and printed
  dots or pencil hatching in the shade.

The preview on the right tries them on a copy of the game's first scene,
beside the game as it is. **Apply my settings** puts them on the game.
**What does it cost?** draws the game as it starts with and without them
and says what they cost a frame, changing nothing. A 2D game's look comes
from its own pictures, so it is refused:

```cashel-call
{
  "space": "2d",
  "tool": "price_look",
  "arguments": {
    "preset": "cartoon"
  },
  "expect": {
    "stops": "this one is 2D"
  }
}
```
