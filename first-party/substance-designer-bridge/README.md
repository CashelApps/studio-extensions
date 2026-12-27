# Bridge for Substance 3D Designer

Make a Studio model's material in your own copy of Adobe Substance 3D Designer, or have the assistant change the material's sliders and bring the maps back. The bridge works on desktop with Designer 12 or newer. It includes Python scripts for Designer and no part of Designer itself.

Start with [the setup guide](docs/index.md). [Make material in Substance Designer](docs/edit.md) keeps a Designer package for each model. [Changing the sliders](docs/render.md) is for the assistant.

## How it works

Studio starts Designer with `--startup-script` and one of this plugin's own scripts. Studio passes the job folder to Designer as an environment variable, never inside code Designer runs. Studio never clicks or types in Designer's window.

Each save, or each job, computes the graph. The script reads its outputs by their usage (base colour, roughness, metallic, normal, ambient occlusion and emissive), or by their names when a graph made by hand has no usages. It packs ambient occlusion, roughness and metal into one picture the way glTF reads them, turns the normal map to OpenGL's direction, puts the maps on every material of the model, keeps everything else about the model, and gives the GLB back to Studio.

## Files and privacy

Studio hands the scripts a local job folder with the chosen GLB and the tool's settings. The scripts keep the Designer package in the game's work folder, and a copy of it from before each change the assistant makes to its sliders. They check the folder and file names they are given, and give back only a GLB through Studio. They make no network requests. Designer itself may contact Adobe for its licence and updates, as it always does.

Save a separate copy of important packages before replacing or clearing local game data. Studio Undo changes the game asset. The package and its earlier copies remain on this computer.

Adobe Substance 3D Designer is made and sold by Adobe. This plugin is not made, endorsed or supported by Adobe. The Designer scripts are released under the MIT licence. See the [notice](NOTICE-cashel.substance-designer-bridge.txt) and the [changes](docs/changes.md).
