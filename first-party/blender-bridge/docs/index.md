# Bridge for Blender

Use desktop Studio with your own copy of Blender to edit a game's model or prepare several models at once. The bridge works with self-contained GLB models of at most 128 MiB each. Include the textures and buffers in the file.

1. Get Blender 4.2 or newer from [blender.org](https://www.blender.org/download/).
2. In Customize, add Bridge for Blender and review its access to your game and the editor. If Studio cannot find Blender, choose your installed program there.
3. Switch the plugin on for the game.
4. Choose a model in Assets or an object that uses it in Objects. Check whether other objects share the same model. Duplicate the asset first if you need a variant.

[Edit in Blender](edit.md) opens a linked collection. [Make lighter in Blender](lighten.md) reduces geometry in the background. The plugin works locally in the desktop editor. Studio starter models that cannot be sent to another program must stay in Studio.

You can also [retopologise, unwrap, rig or bake](prepare.md), [process a folder](folders.md) and [list and use enabled add-on operators](operators.md). Listing and running operators load add-ons with access to your computer. Only enable add-ons you trust.

For background jobs, keep each model within 1,024 mesh objects, two million vertices and six million face corners, counting repeated parts separately. Aim for at most a million QuadriFlow faces across the whole model. Split larger models before processing.

The optional [official Blender Lab connector](https://www.blender.org/lab/mcp-server/) for Blender 5.1 and later can run Python in an open Blender session. It needs separate approval and can reach your files. The bridge's linked saves and background jobs work without it.

See [changes](changes.md) and the [tool reference](REFERENCE.md).

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the arch in Blender."
- "Cut the rock to a quarter of its triangles."
- "Unwrap the crate, then bake its shading."
