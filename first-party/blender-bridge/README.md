# Blender Bridge

Open a Studio model in your own Blender, or reduce its triangle count in a background job. The bridge works on desktop with Blender 4.2 or newer. It includes Python scripts for Blender and no copy of Blender itself.

See [the setup guide](docs/index.md), [Edit in Blender](docs/edit.md) and [Make lighter in Blender](docs/lighten.md).

## Files and privacy

Studio sends the selected model as a self-contained GLB in a local job folder. The editing script keeps a Blender file in the game's work folder and exports the linked collection on save. The scripts reject external image and buffer references. They make no network requests and start Blender with automatic script execution disabled.

Keep your own backup of important scenes. Studio Undo changes the game asset. The working file and previous copies remain on this computer.

The Blender scripts are released under the MIT licence. See the [notice](NOTICE-cashel.blender-bridge.txt) for the full licence and credits, and [changes](docs/changes.md) for recent fixes.
