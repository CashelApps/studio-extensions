# Bridge for Spine

Give a Studio sprite the bones, skin and animation you made in Spine. [Watch exports or import once](docs/index.md). Keep editing your original Spine project and export the same files whenever the pose or artwork changes.

This plugin is made by Cashel and is not made, endorsed or supported by Esoteric Software.

The two tools share a local Python script. Both take one Studio PNG and read [Spine JSON](https://esotericsoftware.com/spine-json-format), a PNG and, for packed art, a [single atlas page](https://esotericsoftware.com/spine-atlas-format). The script uses the standard library, makes no network requests and runs independently of the editor. See [credits and rights](NOTICE-cashel.spine-bridge.txt).

For a real round trip, follow the [artist guide](docs/index.md) in desktop Studio and your licensed editor.
