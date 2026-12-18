# Cashel plugin sources

These are the plugins made by Cashel. Each folder contains a Studio plugin manifest, documentation, a skill and the source it uses. You can inspect a plugin at a specific commit. The folder links below open the source. A Marketplace install also requires a reviewed release and Cashel’s approval.

| Plugin | What it does | Try it with |
| --- | --- | --- |
| [Aseprite Bridge](aseprite-bridge/docs/index.md) | Edit and rescale pixel art in your installed copy of Aseprite. | A copy of a small sprite |
| [Behaviour Trees](behaviour-trees/docs/index.md) | Build and check character behaviours. | A character with patrol points |
| [Blender Bridge](blender-bridge/docs/index.md) | Edit models and reduce geometry in your installed copy of Blender. | A copy of a static model |
| [Camera Kit](camera-kit/docs/index.md) | Frame a target, follow a path or switch cameras by priority. | Two shots with different priorities |
| [Dialogue and Quests](dialogue-quests/docs/index.md) | Give characters conversations and link them to quest objectives. | A short conversation with two choices |
| [FMOD Studio Bridge](fmod-bridge/docs/index.md) | Bring events into your game through FMOD Studio’s scripting terminal and watch for updates. | A test event using your own WAV file |
| [Project Health](project-health/docs/index.md) | Check a game and explain which problems to fix first. | A quick check on a saved game |
| [River Tools](river-tools/docs/index.md) | Carve and inspect flowing rivers on terrain. | A downhill path on a test terrain |
| [Spine Bridge](spine-bridge/docs/index.md) | Watch an export folder or bring a skin and its animations into a 2D game once. | One placed sprite with its own picture |
| [Toon Looks](toon-looks/docs/index.md) | Apply, tune and remove a stylised look in a 3D game. | A scene with several materials |
| [Wwise Bridge](wwise-bridge/docs/index.md) | Bring a selected Wwise event into a game and follow changes through WAAPI. | A test event using a sound already in the game |

The Spine, FMOD Studio and Wwise bridges require a Studio build that supports rig and cue imports. They run locally with Python 3.10 or newer. Check each guide for supported versions and export limits.

## Review a change

Read the manifest and the skill first. Check each declared permission and every program the plugin can start. Compare the implementation with the previous version and try the example in a disposable game. The editor bridges require their respective external applications for an end-to-end editor test.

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

The plugin manifests record the existing proprietary licences. See each plugin’s notices for credits and separately licensed components, including the Blender scripts. Publishing this source does not change those terms.

Keep packages, test keys and editor files out of the source tree. Release listings belong in [plugins](../plugins) after a public release exists and passes the [submission checks](../CONTRIBUTING.md#plugins).
