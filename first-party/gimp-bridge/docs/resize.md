# Resize in GIMP

Choose **Make smaller in GIMP** on a picture in Assets, or type `/gimp-smaller` to the assistant, to halve the picture's width and height. GIMP resizes it in the background and reports the old and new size. Studio brings the result back to the same asset, where Undo reverses the change.

For any other size, ask the assistant. It can give a **percent**, such as 200 to double both sides, or a **width**, a **height** or both in pixels. With a width and height, the picture keeps its shape and fits inside that size. With **keep shape** off, it stretches to exactly that size.

The **method** decides how new pixels are worked out:

- **Cubic**, the default, suits painted pictures and photos.
- **Nearest** keeps pixel art crisp. Use whole multiples, such as 200 or 300 percent, so every pixel grows by the same amount.
- **Linear** is quick and soft. **NoHalo** and **LoHalo** are GIMP's smoother methods, which avoid bright or dark rims round sharp edges.

The result comes back as an 8-bit PNG. The new size must fit 32,767 pixels on each side and 67,108,864 pixels in all. Studio may resize imports according to your picture settings. After resizing a sprite sheet or tile set, check its cell size, spacing and animation in the game.

```cashel-call
{
  "tool": "resize_picture",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "pixels to" }
}
```

```cashel-call
{
  "tool": "resize_picture",
  "arguments": { "asset": "hero", "percent": 200, "method": "nearest" },
  "expect": { "says": "pixels to" }
}
```
