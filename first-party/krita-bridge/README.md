# Bridge for Krita

Paint a game's textures and sprites in your own copy of Krita, or build layers, put on filters, lay out animation frames and make repeating tiles in the background. The bridge works in the desktop Studio with Krita 5.2 or newer. It includes Python scripts for Krita and no copy of Krita itself.

Krita is a trademark of the Stichting Krita Foundation. This plugin is made by Cashel and is not made, endorsed or supported by the Krita Foundation.

Start with [the setup guide](docs/index.md). [Edit in Krita](docs/edit.md) opens a picture to paint on. The other tools run in the background: [tile](docs/tile.md), [filter](docs/filter.md), [layers](docs/layers.md), [animation to sheet](docs/animation.md) and [cut frames](docs/frames.md).

## Files and privacy

Studio hands the scripts a local job folder with the pictures you or the assistant chose as PNG files and the tool's arguments. The layers tool keeps a Krita file of its layers and a short note in the game's work folder. The animation tool also reads the Krita file you or the assistant names. It works on a copy in the job folder and never writes to yours. To run a background job, Studio puts one small file of its own, named `cashel_studio_` and a code, in the folder where Krita's script runner looks for scripts, and takes it away when the job ends. The first job also has the script runner make a folder of its own for brushes and settings, about 85 MB on Linux, which stays. The scripts check the folder and file names they are given and return PNG files through Studio. They make no network requests.

The `tests` folder checks the scripts' own logic with Python 3 alone. On Linux, when Krita's script runner is installed, it also runs each tool in the real Krita.

The Krita scripts are released under the MIT licence. See the [notice](NOTICE-cashel.krita-bridge.txt) for the full licence and credits, and [changes](docs/changes.md).
