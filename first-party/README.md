# Cashel plugin sources

These are the plugins made by Cashel. Each folder contains a Studio plugin manifest, documentation, a skill and the source it uses. You can inspect a plugin at a specific commit. The folder links below open the source. A Marketplace install also requires a reviewed release and Cashel’s approval.

| Plugin | What it does | Try it with |
| --- | --- | --- |
| [Aseprite Bridge](aseprite-bridge/docs/index.md) | Edit and rescale pixel art in your installed copy of Aseprite. | A copy of a small sprite |
| [Behaviour Trees](behaviour-trees/docs/index.md) | Build and check character behaviours. | A character with patrol points |
| [Blender Bridge](blender-bridge/docs/index.md) | Edit a model, simplify or retopologise it, unwrap UVs, rig, bake or use a reviewed add-on operation. | A copy of a static model |
| [Boats and Sea](boats-and-sea/docs/index.md) | Design boats that sail, motor, flood and sink, with storms, races and helm gauges. | A 3D scene with a sea and a player |
| [Boss Fights](boss-fights/docs/index.md) | Build bosses and enemies that warn before they strike, change phase and take turns, with arenas, traps and a boss bar. | A player who can move, and one ready-made boss |
| [Camera Kit](camera-kit/docs/index.md) | Frame a target, follow a path or switch cameras by priority. | Two shots with different priorities |
| [Dialogue and Quests](dialogue-quests/docs/index.md) | Draw branching quests with choices people remember and several endings, with a talk box, tracker and journal. | A quest with one choice and two endings, played through in Try it |
| [Diggable Worlds](diggable-worlds/docs/index.md) | Dig, tunnel, blast and mine ground made of layers, ore and caves, in 3D and flat games. | A flat test level, set up in one press |
| [Houdini Bridge](houdini-bridge/docs/index.md) | Inspect a trusted Houdini Digital Asset and generate a model from its settings. | A local building generator and a copy of a model |
| [Huge Battles](huge-battles/docs/index.md) | Fight battles between armies of thousands, with formations, morale and orders, planned from above. | A flat field and two small armies |
| [Living Crowds](living-crowds/docs/index.md) | Fill streets, squares and stands with thousands of people who react, a town with homes and jobs, and traffic. | A 3D scene with some open ground |
| [Melee Combat](melee-combat/docs/index.md) | Give any character strings of blows, blocks, parries, dodges and lock-on, and build your own combos. | A 3D, side-on or top-down game with a player |
| [Parkour](parkour/docs/index.md) | Give a character slides, vaults, climbs, wall runs, ziplines, a grappling hook and rails, then map where it can go. | A character and a few boxes to climb |
| [Project Health](project-health/docs/index.md) | Check a game and explain which problems to fix first. | A quick check on a saved game |
| [River Tools](river-tools/docs/index.md) | Find, carve, shape and check flowing rivers on terrain. | A downhill path on a test terrain |
| [Skills and Loot](skills-loot/docs/index.md) | Give any game stats, levels, skill trees, abilities, gear and loot, with its screens in five art styles. | A hero, a foe and a chest |
| [Toon Looks](toon-looks/docs/index.md) | Apply, tune and remove a stylised look in a 3D game. | A scene with several materials |
| [Weapon Workshop](weapon-workshop/docs/index.md) | Let players swap a weapon’s parts and looks at a bench, with recoil, aim, handling and range that change with each. | A game with a player: press Set it up |
| [ZBrush Bridge](zbrush-bridge/docs/index.md) | Sculpt in ZBrush, then simplify the mesh and bake detail in Blender. | A copy of a static prop |

## Review a change

Read the manifest and the skill first. Check each declared permission and every program the plugin can start. Compare the implementation with the previous version and try the example in a disposable game. Each bridge needs its named applications for an end-to-end editor test.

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
