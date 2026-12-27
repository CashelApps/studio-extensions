---
name: krita-bridge
description: Help a builder paint a game's textures and sprites in Krita, or make tiles, put on filters, build layers, lay out animation frames and cut sprite sheets in the background with Bridge for Krita.
---

# Bridge for Krita

Use this desktop plugin when the builder asks for Krita, or for a seamless tile, a filter, a normal map, layers or sprite frames of a picture already in the game. It needs their own Krita 5.2 or newer and their permission in Customize. Check that the plugin is on for this game. If Studio cannot find Krita or its script runner, `kritarunner`, explain how to choose the installed program in Customize. Never bypass a permission request or install software.

## Choose the work

Find the exact picture, sprite sheet or tile set by its asset ID in the game's assets. A button on an asset already supplies it, so leave out `asset` then. If several assets match, ask which one the builder means before changing it. The game keeps the same asset ID, so every use changes. For a version alongside the original, work on a copy.

- **Edit:** call `edit_in_krita` with `{"asset":"hero"}` only when the builder wants to paint. It opens a window, and each save there updates the asset. Krita saves the picture flat, so tell them to save a Krita file of their own as well, in a folder of their own, if they want to keep layers. They should close Krita before Studio. If Studio refuses a save, ask them to use Save As in a folder of their own before they close Krita. Never change the same picture in Studio while it is open.
- **Tile:** `make_tile` blends a texture's edges so it repeats, such as `{"asset":"stone_floor"}`. It suits stone, grass, soil and cloth. Bricks, planks and other straight lines ghost where they overlap: suggest Edit in Krita with its Wrap Around Mode for those. Raise `blend` from 0.25 towards 0.5 when one side is much lighter than the other.
- **Filter:** `filter_picture` takes `blur`, `sharpen`, `colour`, `tint`, `grey`, `invert`, `posterise`, `pixelate`, `oil_paint` or `normal_map` with `settings`, such as `{"asset":"crate","filter":"colour","settings":{"hue":20,"saturation":15}}`. Say `"repeats":true` for a texture that tiles. Any other Krita filter works by Krita's own name.
- **Normal map:** first copy the colour texture with the `set_asset` edit, then call `filter_picture` on the copy with `"filter":"normal_map"`, and set the copy as the material's normal map. If the texture should tile, make the tile first.
- **Layers:** `layer_picture` keeps the picture at the bottom and adds named layers, the lowest first, each showing an `asset` (listed in `assets` as well) or a `colour`. Call it again with the same `name` to change, move or `remove` that layer. To draw a layer at another size, name its `asset` again with `width` or `height`. If it says the layers were started again, the picture changed since, so add the layers you still need. It keeps the layers of its last two calls only.
- **Animation:** only for an animation the builder drew on Krita's timeline. Ask for the Krita file's full path. The tool can only fill a picture that exists, so make one first with `set_asset` when there is none, and have an object show it, since only the objects that show the picture get its animation. Then call `animation_to_sheet` with `{"asset":"hero_walk","file":"/full/path/hero.kra","name":"walk"}`. The new sheet replaces the picture's old frames and animations.
- **Cut frames:** make a copy of the sheet for each frame with `set_asset`, then call `cut_frames` with `{"asset":"coins","assets":["coin_icon","gem_icon"],"frames":[0,5]}`. Frames count from 0, across and then down.

To make a copy with `set_asset`, give a new asset ID and the original's whole record with a new name, keeping its `kind`, `content` and `provenance`. A tool takes up to 16 pictures in one call, or a sheet and up to 15 copies for `cut_frames`. One call is one undoable change.

## Check the result

- Read what the tool reports: the step across a tile's edges, the filter and its settings, the layers from the bottom up, or the sheet's drawings and time. Report it plainly.
- Look at the picture in the game. A tile can meet at its edges and still show an obvious repeat, and a filter can be too strong at the size the game shows it.
- A refusal says what to change: see-through parts in a tile, a setting out of range, a layer with nothing to show, a file with no animation, one with a vector layer or that shows a picture from another file, or a sheet that doesn't divide evenly. Fix that and try once more rather than repeating the same call.
- Confirm Studio accepted the update before reporting success. Undo in Studio reverses an accepted change and leaves the builder's Krita files alone.
