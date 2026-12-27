# Bridge for Maya

Edit a game's model, rig or animation in your own copy of Autodesk Maya and bring it back as the same model with its clips, or clean it up, rename its bones to Cashel's standard skeleton or bake its animation in the background. The bridge works in the desktop Studio with Maya 2024 or newer. It includes Python scripts and no copy of Maya: each person who uses it needs their own Maya licence.

Autodesk and Maya are trademarks of Autodesk, Inc. This plugin is made by Cashel and is not made, endorsed or supported by Autodesk.

Start with [the setup guide](docs/index.md). [Edit in Maya](docs/edit.md) keeps a linked Maya file. The other tools run in mayapy, Maya without its window: [clean up](docs/clean_up.md), [rename bones](docs/rename.md), [bake animation](docs/bake.md) and [bring back](docs/update.md).

## Files and privacy

Studio hands the scripts a local job folder with the chosen model as a self-contained GLB and the tool's arguments. The scripts read and write GLB themselves, since Maya has no glTF support of its own. The editing script keeps each model's Maya file, the textures it uses and a note naming its Studio version in the game's work folder. Background jobs work in a scene of their own and save nothing outside the job folder. The scripts check the folder and file names they are given, open Maya files without running the script nodes saved in them, and return GLB files through Studio. Expressions in a Maya file still run, as they do whenever Maya opens one, so only bring in rigs from people you trust. A model goes back with the textures its materials use, read from wherever they are on this computer, and the bridge names any from outside its own folders. The scripts make no network requests.

The scripts have been tested against a stand-in for Maya's Python modules, not yet in Maya itself.

Save a separate copy of important scenes before replacing or clearing local game data. Undo in Studio changes the game's model. The Maya file and any previous copies stay on this computer.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.maya-bridge.txt).
