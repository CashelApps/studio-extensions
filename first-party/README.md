# Cashel plugin sources

These are the plugins made by Cashel. Each folder contains a Studio plugin manifest, documentation, a skill and the source it uses. You can inspect a plugin at a specific commit. The folder links below open the source. A Marketplace install also requires a reviewed release and Cashel’s approval.

| Plugin | What it does | Try it with |
| --- | --- | --- |
| [Behaviour Trees](behaviour-trees/docs/index.md) | Build and check character behaviours. | A character with patrol points |
| [Bridge for Aseprite](aseprite-bridge/docs/index.md) | Edit, rescale, draw and animate pixel art in your installed copy of Aseprite; frames and tags become the game's animations. | A copy of a small animated sprite |
| [Bridge for Audacity](audacity-bridge/docs/index.md) | Edit sounds and music in your installed copy of Audacity, or trim, normalise, loop, vary and split them into stems. | A copy of a short sound effect |
| [Bridge for Blender](blender-bridge/docs/index.md) | Edit a model, simplify or retopologise it, unwrap UVs, rig, bake or use a reviewed add-on operation. | A copy of a static model |
| [Bridge for Figma](figma-bridge/docs/index.md) | Turn menus and HUDs designed in Figma into the game's screens, and update them when the design changes. | A small menu frame in a Figma file you can open |
| [Bridge for FMOD Studio](fmod-bridge/docs/index.md) | Bring events into your game through FMOD Studio’s scripting terminal and watch for updates. | A test event using your own WAV file |
| [Bridge for GIMP](gimp-bridge/docs/index.md) | Edit pictures in your installed copy of GIMP, or resize, filter or cut them out in the background. | A copy of a small sprite on a plain background |
| [Bridge for Houdini](houdini-bridge/docs/index.md) | Inspect a trusted Houdini Digital Asset and generate a model from its settings. | A local building generator and a copy of a model |
| [Bridge for Krita](krita-bridge/docs/index.md) | Paint textures and sprites in your installed copy of Krita, or make tiles, put on filters, build layers and lay out animation frames. | A copy of a small texture |
| [Bridge for LDtk](ldtk-bridge/docs/index.md) | Edit a 2D level in your installed copy of LDtk. | A copy of a small LDtk project |
| [Bridge for MagicaVoxel](magicavoxel-bridge/docs/index.md) | Edit voxel models in your installed copy of MagicaVoxel. | A copy of a small `.vox` model |
| [Bridge for Marvelous Designer](marvelous-designer-bridge/docs/index.md) | Make clothes for a character in your installed copy of Marvelous Designer and bring them back fitted to its bones. | A copy of a rigged character |
| [Bridge for Maya](maya-bridge/docs/index.md) | Edit models, rigs and animation in your installed copy of Maya, or clean up, rename bones or bake animation in the background. | A copy of a small rigged character |
| [Bridge for Photoshop](photoshop-bridge/docs/index.md) | Edit pictures in your own Photoshop on a Mac, or resize a set, play an action, export layers as sprites or make a texture tile in the background. | A copy of a small texture |
| [Bridge for REAPER](reaper-bridge/docs/index.md) | Edit sounds and music in your installed copy of REAPER, or trim, normalise, loop, vary and split them into stems. | A copy of a short sound effect |
| [Bridge for Spine](spine-bridge/docs/index.md) | Watch an export folder or bring a skin and its animations into a 2D game once. | One placed sprite with its own picture |
| [Bridge for Substance 3D Designer](substance-designer-bridge/docs/index.md) | Make a model's material in your installed copy of Substance 3D Designer, or change its sliders from the assistant. | A copy of a small model with a UV map |
| [Bridge for Substance 3D Painter](substance-painter-bridge/docs/index.md) | Paint a model in your installed copy of Substance 3D Painter, or texture it in one go with a smart material. | A copy of a small model with a UV map |
| [Bridge for Tiled](tiled-bridge/docs/index.md) | Edit a 2D level, or have the assistant change it, in your installed copy of Tiled. | A copy of a small Tiled map |
| [Bridge for Wwise](wwise-bridge/docs/index.md) | Bring a selected Wwise event into a game and follow changes through WAAPI. | A test event using a sound already in the game |
| [Bridge for ZBrush](zbrush-bridge/docs/index.md) | Sculpt in ZBrush, then simplify the mesh and bake detail in Blender. | A copy of a static prop |
| [Camera Kit](camera-kit/docs/index.md) | Frame a target, follow a path or switch cameras by priority. | Two shots with different priorities |
| [Dialogue and Quests](dialogue-quests/docs/index.md) | Give characters conversations and link them to quest objectives. | A short conversation with two choices |
| [Project Health](project-health/docs/index.md) | Check a game and explain which problems to fix first. | A quick check on a saved game |
| [River Tools](river-tools/docs/index.md) | Carve and inspect flowing rivers on terrain. | A downhill path on a test terrain |
| [Toon Looks](toon-looks/docs/index.md) | Apply, tune and remove a stylised look in a 3D game. | A scene with several materials |

The Spine, FMOD Studio and Wwise bridges require a Studio build that supports rig and cue imports. They run locally with Python 3.10 or newer. Check each guide for supported versions and export limits.

## Review a change

Read the manifest and the skill first. Check each declared permission and every program the plugin can start. Compare the implementation with the previous version and try the example in a disposable game. Each editor bridge requires its external application for an end-to-end editor test.

On a computer with the Studio command-line tools, run the following from the repository root, substituting the folder you want to check.

```sh
python scripts/first_party.py
cashel-studio plugin check --for-review first-party/camera-kit
cashel-studio plugin test first-party/camera-kit
```

For a local build, run `python scripts/first_party.py --compare camera-kit <path-to-package>` from this checkout. This checks every source file against the package and verifies its file list. Read the generated `NOTICE` and `docs/REFERENCE.md` before approving a release.

The plugin skills are also available individually. If you already have the plugin, it includes the same skill. Keep just one copy in Studio.

A directory skill can be read independently. Its plugin tools are available only after the person installs the plugin and enables it for a game. The plugin folders are the source of the bundled skills. See [Contributing](../CONTRIBUTING.md#skills) to refresh the directory copies.

## Distribution

The plugin manifests record the existing proprietary licences. See each plugin’s notices for credits and separately licensed components, including the Blender, GIMP, Krita, Photoshop and Substance scripts. Publishing this source does not change those terms.

Keep packages, test keys and editor files out of the source tree. Release listings belong in [plugins](../plugins) after a public release exists and passes the [submission checks](../CONTRIBUTING.md#plugins).
