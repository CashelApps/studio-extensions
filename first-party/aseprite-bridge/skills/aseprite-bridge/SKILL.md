---
name: aseprite-bridge
description: Help an artist edit a Studio PNG, sprite sheet or tile set in Aseprite, or enlarge pixel art with nearest-neighbour scaling.
---

# Aseprite Bridge

Use this desktop plugin when the artist asks for Aseprite or a whole-number enlargement of existing pixel art. It requires their own Aseprite 1.3 or newer and permission in Customize. Check that the plugin is on for this game. If Studio cannot find it, explain how to choose the installed program in Customize. Never bypass a permission request or install software.

## Choose the work

Use one picture per call. When an asset button supplies the picture, omit the `asset` argument. Never scale or replace it in Studio or open a second linked window while the artist is editing.

Find the exact PNG asset ID in the game's assets. A button on an asset already supplies that context. If several assets match, resolve which one the artist means before changing it. The game keeps the same asset ID, so every use changes. For a variant, work on a duplicate.

- To enlarge a 16 × 24 hero to 64 × 96, call `scale_pixel_art` with `{"asset":"hero","times":4}`. It runs in the background. Use whole factors from 2 to 8, default 2. For a 24 × 24 source and a 60 × 60 goal, explain that the nearest whole factors yield 48 × 48 or 72 × 72. Get the artist's choice.
- To let the artist paint, choose **Edit in Aseprite** on the asset or use `edit_in_aseprite` with `{"asset":"hero"}` when available. It opens a window. Only open it when the artist wants to work in the editor.

## Check the result

- Scale multiplies pixel count by the square of the factor. The output must fit 32,767 pixels on each side and 67,108,864 total. Report the measured size and check Studio's imported size. A 4× enlargement of 16-pixel tiles needs 64-pixel cells if that size is retained. Verify margins, spacing, pivots and playback in the game.
- Painting exports a flattened first frame on save. Keep a sheet arranged on one canvas. Other frames and layers remain in the local document. **Save As** to another filename detaches that copy. Close Aseprite when finished.
- An older window can overwrite newer Studio edits. If Studio or another window changed the picture, stop saving the linked document. Use **Save As** to a different filename, close the session and reopen the current picture from Studio. Reconcile edits from the separate copy.
- Confirm Studio accepted the update before reporting success. Undo in Studio reverses an accepted change and leaves the layered document alone.
