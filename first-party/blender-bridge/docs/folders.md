# Process a folder of models

## Models in Studio

Import the folder's self-contained GLBs into your game. Choose the model IDs in filename order and send up to 16 different IDs with each call. Every model in a call gets the same operation and settings in its own scene. Each successful call makes one undoable change for the updated assets. If a batch exceeds five minutes, retry in smaller groups.

For example, to keep roughly half the triangles in two models, use `lighten_model` with `{"assets":["arch","bridge"],"keep":0.5}`. Check which objects share those assets first. Close any linked editing sessions before processing a batch.

Use the same `assets` field for [model preparation](prepare.md) or an [approved add-on operation](operators.md). Open a linked editing session or list add-on settings on just one model at a time.

## Files on your computer

You can also run the included folder script yourself with Blender from a terminal. Give it the absolute path of a folder of GLBs. Give it up to 128 models of at most 128 MiB each. It processes only the regular GLB files directly inside that folder, skips subfolders and refuses linked input files. Keep originals and backups. If one file fails, check any earlier copies before using them.

From this plugin's folder, with Blender on your command path, run a command like this one. Replace the example folder with your own.

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P blender/folder.py -- lighten_model "/absolute/path/to/props"
```

Choose `lighten_model`, `retopologise_model`, `unwrap_model`, `rig_model` or `bake_model`. This command uses the default settings. It prints the name of a new `converted-` folder inside the source folder. Original files stay in place. The command works outside Studio, so it leaves game assets alone. Import the copies you want to use.
