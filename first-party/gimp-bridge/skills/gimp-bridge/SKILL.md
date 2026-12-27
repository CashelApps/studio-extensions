---
name: gimp-bridge
description: Help an artist edit a Studio PNG, sprite sheet or tile set in GIMP, or resize, filter or cut out a picture with GIMP in the background.
---

# Bridge for GIMP

Use this desktop plugin when the artist asks for GIMP, or wants a picture resized, filtered, given a see-through background, trimmed or cut to fewer colours. It needs their own GIMP 3.0 or newer, approval in Customize and the plugin switched on for this game. GIMP 2.10 does not work. If Studio cannot find GIMP, explain how to choose the installed program in Customize. A GIMP installed as a Snap on Linux cannot see Studio's job folder: suggest GIMP from gimp.org, Flatpak or the system's packages. Never install software or bypass a permission request.

## Choose the work

Use one picture per call. When an asset button supplies the picture, omit the `asset` argument. Otherwise find the exact PNG asset ID in the game's assets, and if several match, ask which one the artist means. The result replaces the picture under the same asset ID, so every use changes. For a variant, work on a duplicate. Never change a picture in Studio, or open a second window on it, while the artist is editing it in GIMP.

The background tools run hidden and change the picture straight away as one undoable change. A button or slash command gives no settings, so each tool's defaults are what it does then:

- `resize_picture`: give `percent` from 1 to 1000, or `width`, `height` or both in pixels. With neither it halves the picture, as **Make smaller in GIMP** and `/gimp-smaller` do. With both, the picture fits inside and keeps its shape unless `keep_shape` is false. Use `"method":"nearest"` for pixel art and whole multiples such as 200 or 300 percent. The default `cubic` suits painted pictures and photos. To double a 32 × 32 pixel-art sprite, use `{"asset":"hero","percent":200,"method":"nearest"}`. To fit a 1920 × 1080 backdrop into 960 × 960, use `{"asset":"backdrop","width":960,"height":960}`, which gives 960 × 540.
- `filter_picture`: one `filter` per call, with an optional `amount`. It has no button, so run it when the artist asks for a filter. Blur 0.5 to 100 pixels (2), sharpen 0.1 to 10 (0.5), pixelate block size 2 to 256 (4), brightness, contrast and saturation -100 to 100 (20, 20, 30), hue -180 to 180 (30), colorize hue 0 to 360 (200), posterize 2 to 64 levels (8). Grayscale, invert and auto_levels take no amount; leave it out. To darken a sky, use `{"asset":"sky","filter":"brightness","amount":-25}`.
- `tidy_picture`: `transparent` is `background` (the area joined to the corners matching the top-left colour) or a colour like `#ff00ff` (that colour everywhere). `tolerance` 0 to 100 goes with it; start at 0. `trim` cuts see-through edges. `colours` 2 to 256 makes an indexed picture, with optional `dither`, which pixel art should leave off. They run in that order. With none of `transparent`, `trim` or `colours` given it clears the background and trims, as **Cut out in GIMP** and `/gimp-cut-out` do, and `{"trim":false}` alone clears the background without trimming. To cut out a sprite drawn on magenta, use `{"asset":"hero","transparent":"#ff00ff","trim":true}`.

Only open a window when the artist wants to work in GIMP themselves. Choose **Edit in GIMP** on the asset, or use `edit_in_gimp` with `{"asset":"hero"}` when available. Studio starts a separate GIMP window with a layered working file. Each Ctrl+S or Cmd+S sends a flat PNG of what shows. Hidden layers stay out. **Save As** to another filename makes a separate copy. Closing the picture's window ends the link. A save made just before quitting GIMP is sent by the next **Edit in GIMP** on that picture.

## Check the result

- Report what the tool said, including measured sizes, and confirm Studio accepted the update. Undo in Studio reverses an accepted change and leaves GIMP's working file alone.
- Every tool brings back an 8-bit PNG, so a 16-bit picture loses its extra depth.
- Resizing and trimming change the picture's size, and trimming moves its centre. Check sprite sheet cells, tile spacing, pivots and animation in the game. Pictures must stay within 32,767 pixels a side and 67,108,864 in all.
- Filters turn grey and indexed pictures into full colour. Blur and sharpen also change see-through edges. Run one filter at a time and look before the next.
- Cutting colours makes partly see-through pixels fully see-through or solid. Check soft edges, shadows and glows.
- A background tool has four minutes. If GIMP stops with a problem, pass on its words and change nothing else.
- Edit in GIMP refuses a second window on a picture that is still open. If GIMP stopped by itself, the artist can try again after two minutes.
- If the picture changed in Studio while GIMP had it open, Studio refuses the artist's next save and keeps the newer picture. The artist should use **Save As** to another filename, close the window and reopen the current picture from Studio.

GIMP is free software made by the GIMP team. This plugin is made by Cashel and is not made, endorsed or supported by the GIMP team.
