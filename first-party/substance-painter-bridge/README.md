# Bridge for Substance 3D Painter

Paint a Studio model in your own copy of Adobe Substance 3D Painter, or have the assistant texture it in one go with a smart material or a plain fill. The bridge works on desktop with Painter 10.0 or newer. It includes Python scripts for Painter and no part of Painter itself.

Start with [the setup guide](docs/index.md). [Paint in Substance Painter](docs/edit.md) keeps a Painter project for each model. [Texturing in one go](docs/texture.md) is for the assistant.

## How it works

Painter runs no script it is handed on its command line. It loads its Python plugins from the folders its `SUBSTANCE_PAINTER_PLUGINS_PATH` setting names. Studio starts Painter with that setting naming this plugin's `painter/loader` folder, and with Python told to write no cache files there. The one plugin in that folder runs the tool's script that Studio names, and only one of this plugin's own scripts in its `painter` folder. Started any other way it does nothing. Studio never clicks or types in Painter's window.

Studio passes the script's location and the job folder to Painter as environment variables, never inside code Painter runs. This needs a Studio release whose app bridges can name a plugin folder for Painter. An older Studio cannot add the plugin.

Each save makes Painter export the model's maps with the plugin's own export settings: colour (with see-through from Opacity on a model that uses it), one picture packing ambient occlusion, roughness and metal the way glTF reads them, the normal map in OpenGL's direction, and glow from Emissive when the project has that channel. The script puts those maps on the model's own materials, keeps everything else about the model, and gives the GLB back to Studio.

## Files and privacy

Studio hands the scripts a local job folder with the chosen GLB and the tool's settings. The scripts keep the Painter project and two small notes, naming the model's Studio version and its shape, in the game's work folder. While a project is open in a window, a third note there says so. They check the folder and file names they are given, and give back only a GLB through Studio. They make no network requests. Painter itself may contact Adobe for its licence and updates, as it always does.

Save a separate copy of important projects before replacing or clearing local game data. Studio Undo changes the game asset. The project and previous copies remain on this computer.

Adobe Substance 3D Painter is made and sold by Adobe. This plugin is not made, endorsed or supported by Adobe. The Painter scripts are released under the MIT licence. See the [notice](NOTICE-cashel.substance-painter-bridge.txt) and the [changes](docs/changes.md).
