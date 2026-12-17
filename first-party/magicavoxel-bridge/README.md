# Bridge for MagicaVoxel

Edit a Studio voxel model in your own copy of MagicaVoxel. Each save you make there comes back to the same asset as one change you can undo. The bridge works in the desktop Studio on macOS and Windows, the two systems MagicaVoxel is made for. It includes no copy of MagicaVoxel and no scripts.

Start with [the setup guide](docs/index.md), then read [Edit in MagicaVoxel](docs/edit.md).

## Files and privacy

Studio writes the model's MagicaVoxel file into a local job folder and opens MagicaVoxel on that file. Saving it in MagicaVoxel brings the file back through Studio's own import, which makes the model the game draws and keeps the new `.vox` file beside it for the next edit. The plugin makes no network requests and runs nothing inside MagicaVoxel.

Save a separate copy of important work before replacing or clearing local game data. Studio Undo changes the game asset. Files you save elsewhere with Save As stay on this computer.

This plugin is not made, endorsed or supported by MagicaVoxel's maker. See [changes](docs/changes.md) and [credits](NOTICE-cashel.magicavoxel-bridge.txt).
