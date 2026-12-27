# Bridge for Substance 3D Designer

Use Adobe Substance 3D Designer to make a model's material from desktop Studio, or let the assistant change the material's sliders. The bridge works with GLB models and runs on your own computer.

1. Install Substance 3D Designer 12 or newer from Adobe or Steam, and sign in to it once so it opens without asking.
2. In Customize, add Bridge for Substance 3D Designer and review its access to your game and the app. If Studio cannot find Designer, choose your installed program there.
3. Switch the plugin on for the game.
4. In Assets or Objects, choose the model. It needs a UV map. If it has none, unwrap it first, for example with Bridge for Blender.

[Make material in Substance Designer](edit.md) opens the model's material graph in a Designer window, and each save sends the maps back. Ask the assistant to [change the material's sliders](render.md), for example "make the crate's material rougher and twice as busy". Each update changes every use of that model as one change you can undo. Duplicate the asset first if you need a variant.

One material covers the whole model: every material of the model gets the same maps. The textures a model already had in Studio are replaced.

On Linux, use **Make material in Substance Designer**. Reading and changing the sliders from the chat needs a screen, which Studio does not give a hidden program there yet.

The plugin and Designer run only in desktop Studio. Keep a backup of important packages. See the [changes](changes.md) and the [tool reference](REFERENCE.md).

Adobe Substance 3D Designer is made and sold by Adobe. This plugin is made by Cashel. It is not made, endorsed or supported by Adobe, and it includes no part of Designer.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the crate's material in Substance Designer."
- "Which sliders does the crate's material have?"
- "Make the crate's material rougher."
