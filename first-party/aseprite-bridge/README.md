# Bridge for Aseprite

Edit a Studio picture in your own copy of Aseprite, enlarge pixel art by a whole number using nearest neighbour, or let the assistant draw and animate it from words. Animation frames, tags and frame times come back to the game as its animations. The bridge works on desktop with Aseprite 1.3 or newer. It includes its own Lua scripts and no copy of Aseprite.

Start with [the setup guide](docs/index.md). [Edit in Aseprite](docs/edit.md) keeps a layered working document. [Make bigger in Aseprite](docs/scale.md) resizes a PNG in the background. [Draw in Aseprite](docs/draw.md) draws from words.

## Files and privacy

Studio hands the scripts a local job folder with the selected PNG, its frame data when it has frames, and the tool arguments. The editing script keeps the layered file and a note identifying its Studio version in the game's work folder. While a picture is open, it also writes a small note there every second saying the window is open, and reads drawings that Draw in Aseprite leaves beside it. The scripts validate the assigned filenames and return a PNG, with its frame data when it has frames, through Studio. They make no network requests.

Save a separate copy of important layered work before replacing or clearing local game data. Studio Undo changes the game asset. The working document and previous copies remain on this computer.

Aseprite is made by Igara Studio S.A. This plugin is not made, endorsed or supported by Igara Studio. See [changes](docs/changes.md) and [credits](NOTICE-cashel.aseprite-bridge.txt).
