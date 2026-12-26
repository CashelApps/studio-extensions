# Resize in Photoshop

Choose **Make smaller in Photoshop** on a picture in Assets, or type `/photoshop-smaller` to the assistant, to halve the picture's width and height. Photoshop resizes it in the background and reports the old and new size. Studio brings the result back to the same asset, where Undo reverses the change.

Ask the assistant to resize a set of pictures the same way in one go, up to 32 at a time, as one change you can undo. It can give a **percent**, such as 200 to double both sides, or a **width**, a **height** or both in pixels. With a width and height, each picture keeps its shape and fits inside that size. With **keep shape** off, it stretches to exactly that size.

The **method** decides how new pixels are worked out:

- **Automatic**, the default, is Photoshop's own choice for making smaller or larger.
- **Nearest** keeps pixel art crisp. Use whole multiples, such as 200 or 300 percent, so every pixel grows by the same amount.
- **Bicubic**, **smoother** and **sharper** are Photoshop's bicubic methods, **bilinear** is quick and soft, and **preserve details** suits enlarging photos.

The result comes back as an 8-bit PNG. The new size must fit 32,767 pixels on each side and 67,108,864 pixels in all. Studio may resize imports according to your picture settings. After resizing a sprite sheet or tile set, check its cell size, spacing and animation in the game.

```cashel-call
{
  "tool": "resize_pictures",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "pixels to" }
}
```

```cashel-call
{
  "tool": "resize_pictures",
  "arguments": { "assets": ["hero", "hero_run"], "percent": 200, "method": "nearest" },
  "expect": { "says": "pixels to" }
}
```
