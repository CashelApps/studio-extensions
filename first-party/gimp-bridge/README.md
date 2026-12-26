# Bridge for GIMP

Edit a Studio picture in your own copy of GIMP, or resize it, filter it or cut it out in a hidden GIMP. The bridge works on desktop with GIMP 3.0 or newer. It includes Python scripts for GIMP and no part of GIMP itself.

Start with [the setup guide](docs/index.md). [Edit in GIMP](docs/edit.md) keeps a layered working file. [Resizing](docs/resize.md), [filters](docs/filter.md) and [cutting out](docs/tidy.md) work in the background.

## How it works

Studio starts GIMP with its own command-line options. It never clicks or types in GIMP's window. For a background job it runs `gimp -i` with no window and asks GIMP's Python to run one of this plugin's scripts on the picture, then GIMP quits. For editing it starts a separate GIMP with a window, and the script opens the picture, saves the working file and looks for each later save of it.

Studio passes the script's location and the job folder to GIMP as environment variables, never inside the code GIMP runs, so a folder's name cannot change what that code does. This needs a Studio release that sets those variables for app bridges. An older Studio cannot add the plugin.

## Files and privacy

Studio hands the scripts a local job folder with the chosen PNG and the tool's settings. The editing script keeps the layered XCF file and a note naming its Studio version in the game's work folder. The scripts check the folder and file names they are given, and give back only a flat PNG through Studio. They make no network requests.

Save a separate copy of important layered work before replacing or clearing local game data. Studio Undo changes the game asset. The working file and previous copies remain on this computer.

GIMP is made by the GIMP team under the GNU General Public License. This plugin is not made, endorsed or supported by the GIMP team. The GIMP scripts are released under the MIT licence. See the [notice](NOTICE-cashel.gimp-bridge.txt) and the [changes](docs/changes.md).
