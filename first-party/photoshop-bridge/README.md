# Bridge for Photoshop

Edit a Studio picture in your own Adobe Photoshop on a Mac, or resize a set, play an action, export layers as sprites or make a texture tile in the background. The bridge works on desktop Studio on macOS with Photoshop 2021 or newer. It includes scripts for Photoshop and no part of Photoshop itself.

Start with [the setup guide](docs/index.md). [Edit in Photoshop](docs/edit.md) keeps a layered working file. [Resizing](docs/resize.md), [actions](docs/action.md), [exporting layers](docs/layers.md) and [making a texture tile](docs/tile.md) work in the background.

## How it works

Studio runs macOS's own `osascript` with this plugin's driver, `photoshop/drive.js`. The driver asks Photoshop to run one of the plugin's scripts through Photoshop's own `do javascript` scripting command. It never clicks or types in Photoshop's window, and it needs no screen recording or accessibility permission. macOS asks once whether Cashel Studio may control Adobe Photoshop.

Photoshop has no hidden mode, so a background job opens Photoshop if it is not running. When the job opened it and no document is open afterwards, the driver quits it again. For editing, the driver asks Photoshop to open the working file and then watches that file from outside Photoshop, so Photoshop stays free. Each settled save is sent to Studio until the file's window closes or Photoshop quits.

Studio passes the job folder to the driver as an environment variable, and the driver passes the script and folder paths to Photoshop as the scripting command's arguments, never inside the code Photoshop runs, so a folder's name cannot change what that code does. This needs a Studio release that sets that variable for app bridges. An older Studio cannot add the plugin.

Windows is not supported yet: there the driver would be PowerShell, which needs different program arguments from macOS, and the Studio's bridge kit gives one argument list for every system.

## Files and privacy

Studio hands the scripts a local job folder with the chosen PNGs and the tool's settings. The editing script keeps the layered PSD file and a note naming its Studio version in the game's work folder. The scripts check the folder and file names they are given, and give back only flat PNGs through Studio. They make no network requests. A Photoshop action you ask for runs as you recorded it, so pick actions that only change the picture.

Save a separate copy of important layered work before replacing or clearing local game data. Studio Undo changes the game asset. The working file and previous copies remain on this computer.

Adobe and Photoshop are trademarks of Adobe. This plugin is not made, endorsed or supported by Adobe, and each person needs their own Photoshop licence. The Photoshop scripts are released under the MIT licence. See the [notice](NOTICE-cashel.photoshop-bridge.txt) and the [changes](docs/changes.md).
