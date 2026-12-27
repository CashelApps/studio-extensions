# Bridge for Blender

Edit a Studio model in your own Blender or prepare a batch of models in the background. The bridge works on desktop with Blender 4.2 or newer. It includes Python scripts for Blender and no copy of Blender itself.

This plugin is made by Cashel and is not made, endorsed or supported by the Blender Foundation.

- [Get started](docs/index.md)
- [Edit in Blender](docs/edit.md)
- [Make lighter in Blender](docs/lighten.md)
- [Retopologise, unwrap, rig or bake](docs/prepare.md)
- [Use installed add-ons](docs/operators.md)
- [Process a folder of models](docs/folders.md)

## Files and privacy

Studio sends the selected models as self-contained GLBs in a local job folder. The editing script keeps a Blender file in the game's work folder and exports the linked collection on save. The scripts reject external image and buffer references and disable automatic execution of embedded scripts.

Listing or using add-on operators loads your enabled Blender add-ons. Like other Blender scripts, add-ons can access your files and network. Keep only trusted add-ons enabled. Each operator also needs your local approval before the bridge can call it.

Keep your own backup of important scenes. Studio Undo changes the game assets. The working file and previous copies remain on this computer.

The Blender scripts are released under the MIT licence. See the [notice](NOTICE-cashel.blender-bridge.txt) for the full licence and credits, and [changes](docs/changes.md) for recent updates.
