# Put on a filter in Krita

Ask the assistant to change how a picture looks, such as "sharpen the crate texture" or "make the leaves more orange". The background tool puts one of Krita's filters on it. Studio imports the result into the same asset, where Undo reverses the change.

| `filter` | What it does | `settings` |
| --- | --- | --- |
| `blur` | Softens the picture | `radius` 0.5 to 100 pixels, usually 2 |
| `sharpen` | Brings out edges | `amount` 0.05 to 5, usually 0.5, and `radius` 1 to 20, usually 1 |
| `colour` | Moves every colour | `hue` -180 to 180 degrees, `saturation` and `lightness` -100 to 100, all usually 0 |
| `tint` | Gives the whole picture one hue | `hue` 0 to 360, usually 30, `saturation` 0 to 100, usually 50, and `lightness` -100 to 100 |
| `grey` | Takes the colour out | none |
| `invert` | Swaps light and dark | none |
| `posterise` | Leaves a few steps of each colour | `steps` 2 to 128, usually 6 |
| `pixelate` | Makes square blocks of one colour | `size` 2 to 256 pixels, usually 8 |
| `oil_paint` | Paints the picture in short strokes | `brush` 1 to 20, usually 4, and `smooth` 10 to 255, usually 30 |
| `normal_map` | Makes a normal map, reading bright as high | `radius` 1 to 20, usually 1 |

- Any other of Krita's filters works by Krita's own name for it, such as `edge detection`, with Krita's own settings. If a name or a setting is wrong, the tool lists the ones there are. A few settings hold a colour or a file, which the tool can't set, and words are letters, digits, spaces and `, . _ # + -` only.
- Say `repeats` for a texture that tiles. The filter then reads past each edge as if the picture went on, so opposite edges still meet. It draws the picture larger for that, so the very largest pictures are refused.
- Several pictures can take the same filter in one call with `assets`, as one undoable change.
- A normal map replaces the picture it is made from, so copy the colour texture first and run the filter on the copy. Its green side is up, as Studio's materials expect.

```cashel-call
{
  "tool": "filter_picture",
  "arguments": { "asset": "crate_normal", "filter": "normal_map", "settings": { "radius": 2 }, "repeats": true },
  "socket": "assistant.commands",
  "expect": { "says": "normal_map" }
}
```
