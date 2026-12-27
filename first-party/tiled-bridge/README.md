# Bridge for Tiled

Edit a 2D level in your own copy of Tiled, or have the assistant change it there. The bridge works on desktop with Tiled 1.10 or newer. It includes one JavaScript job script and no copy of Tiled.

Start with [the setup guide](docs/index.md). [Edit in Tiled](docs/edit.md) opens the level's map for you. [Change a level in Tiled](docs/change.md) is the assistant's way to change the same map.

## Files and privacy

Studio hands Tiled a local job folder with the level's map and the tilesets and pictures it names. The job script checks the job file and the level's place in its folder, copies the level's own files into the folder Studio reads back, changes the map and saves it in Tiled's own format. It makes no network requests.

Studio reads back only the level's map, tilesets and pictures, never a link or a hidden file. Studio Undo changes the game. Your Tiled files stay on this computer. When you use Save As, pick a folder of your own: the folder Studio opens a map in is only for that edit.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.tiled-bridge.txt).
