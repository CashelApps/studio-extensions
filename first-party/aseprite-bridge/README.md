# Aseprite Bridge

Edit a Studio picture in your own copy of Aseprite, or enlarge pixel art by a whole number using nearest neighbour. The bridge works on desktop with Aseprite 1.3 or newer. It includes two Lua scripts and no copy of Aseprite.

Start with [the setup guide](docs/index.md). [Edit in Aseprite](docs/edit.md) keeps a layered working document. [Make bigger in Aseprite](docs/scale.md) resizes a PNG in the background.

## Files and privacy

Studio hands the scripts a local job folder with the selected PNG and the tool arguments. The editing script keeps the layered file and a note identifying its Studio version in the game's work folder. The scripts validate the assigned filenames and return a flat PNG through Studio. They make no network requests.

Save a separate copy of important layered work before replacing or clearing local game data. Studio Undo changes the game asset. The working document and previous copies remain on this computer.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.aseprite-bridge.txt).
