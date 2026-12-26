# Bridge for LDtk

Edit a 2D level in your own copy of LDtk. The bridge works on desktop. It includes no scripts and no copy of LDtk: Studio opens LDtk on the level's project and reads each save back.

Start with [the setup guide](docs/index.md). [Edit in LDtk](docs/edit.md) explains what comes back.

## Files and privacy

Studio hands LDtk a local job folder with the level's project and the level files and pictures it names. Studio reads back only the project, its level files and their pictures, never a link or a hidden file. The plugin makes no network requests.

Studio Undo changes the game. Your LDtk files stay on this computer.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.ldtk-bridge.txt).
