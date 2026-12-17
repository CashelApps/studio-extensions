# Filters in GIMP

Ask the assistant to run a GIMP filter on a picture, such as "blur the hero a little" or "make the sky tiles less saturated". GIMP runs one filter in the background on the whole picture. Studio brings the result back to the same asset, where Undo reverses the change. There is no button for filters, because a button can't say which filter you want.

| Filter | Amount | Usual |
| --- | --- | --- |
| Blur | 0.5 to 100 pixels | 2 |
| Sharpen | 0.1 to 10 | 0.5 |
| Pixelate | block size, 2 to 256 pixels | 4 |
| Brightness | -100 to 100 | 20 |
| Contrast | -100 to 100 | 20 |
| Saturation | -100 to 100 | 30 |
| Hue | -180 to 180 degrees | 30 |
| Colorize | hue, 0 to 360 | 200 |
| Posterize | 2 to 64 levels | 8 |
| Grayscale | none | |
| Invert | none | |
| Auto levels | none | |

With no amount, the filter uses the usual one. Negative brightness, contrast and saturation lower them. Colorize tints the whole picture with one hue: 0 is red, 120 green and 240 blue. Auto levels stretches the colours to use the full range.

Every filter works on colour pictures, so a grey or indexed picture comes back in full colour and looks the same apart from the filter. The result is an 8-bit PNG. Blur and sharpen also soften or harden see-through edges. The assistant runs one filter at a time, so you can check each result before the next.

```cashel-call
{
  "tool": "filter_picture",
  "arguments": { "asset": "hero", "filter": "blur", "amount": 3 },
  "expect": { "says": "blurred" }
}
```
