# Bridge for Maya

Use desktop Studio with your own copy of Autodesk Maya to edit a game's model, rig or animation, and bring it back as the same model with its clips. The bridge works with self-contained GLB models. Include the textures and buffers in the file.

1. Install Maya 2024 or newer from [Autodesk](https://www.autodesk.com/products/maya/) and sign in to your Maya licence. The bridge includes no copy of Maya.
2. In Customize, add Bridge for Maya and review its access to your game and the editor. Studio looks for Maya and for mayapy, the copy of Maya without its window that runs the background tools. If it can't find them, choose your installed programs there.
3. Switch the plugin on for the game.
4. Choose a model in Assets or an object that uses it in Objects. Check whether other objects share the same model. Duplicate the asset first if you need a variant.

| Tool | What it does |
| --- | --- |
| [Edit in Maya](edit.md) | Opens the model in Maya's window, with its rig and clips. Each save comes back. |
| [Clean up in Maya](clean_up.md) | Joins loose points, prunes tiny skin weights and removes empty groups in the background. |
| [Rename bones in Maya](rename.md) | Renames a character's bones to Cashel's standard skeleton, keeping every clip. |
| [Bake animation in Maya](bake.md) | Bakes a rig's IK and constraints into plain keys, and can change the frame rate. |
| [Bring back from Maya](update.md) | Sends work you saved in Maya while Studio wasn't watching. |

Every tool replaces the same Studio asset in one undoable change. Studio starter models that can't be sent to another program must stay in Studio.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the knight in Maya."
- "Check how the knight's bones match Cashel's skeleton, but don't change anything yet."
- "Bake the knight's animation at 30 frames a second."
- "Bring back what I saved in Maya."

## What comes through

Meshes, UVs, vertex colours, normals, materials with their textures, skeletons, skin weights and animation clips. Maya works in centimetres and Studio in metres, so the bridge scales by 100 each way. Each clip is a named time slider bookmark in Maya, after a rest pose on frame 0. Notes the game keeps on objects, materials and clips, such as a clip's moments, come back too. A clip's moments stay at the times they had, so check them in the game after you change a clip's timing. A clip you rename goes back without them.

The bridge refuses a model with blend shapes (morph targets), a second set of texture positions, compression such as Draco or more than an hour of animation. Extra parts of a material's look, such as clear coat or a stronger glow, are lost on the way through Maya. The bridge names them when it opens the model and in each background tool's answer.

See [changes](changes.md) and the [tool reference](REFERENCE.md).
