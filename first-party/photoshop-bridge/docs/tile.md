# Make tileable in Photoshop

Choose **Make tileable in Photoshop** on a picture in Assets, or type `/photoshop-tile` to the assistant, to make a texture repeat without visible seams. Photoshop wraps a copy of the picture round by half its width, so the edges that will meet sit in the middle, and blends a soft band across them into the picture. It then does the same from top to bottom. The picture keeps its size.

Ask the assistant for a **direction**: **both** (the default), **across** for a strip that repeats left to right, or **down** for one that repeats top to bottom. The **blend**, from 10 to 100 percent and 75 by default, sets how wide the soft band is. A wider blend hides seams in busy textures such as grass, rock or bark. A narrower one keeps more of the picture as it was, which suits textures with clear shapes.

Look at the result tiled in the game. Strong shapes such as a single stone can show twice near the blend. Lighting that changes across the picture, such as a shadow on one side, still shows as a repeating pattern: even it out first.

```cashel-call
{
  "tool": "make_tileable",
  "arguments": { "asset": "grass" },
  "socket": "tab.assets.item",
  "expect": { "says": "tiles" }
}
```
