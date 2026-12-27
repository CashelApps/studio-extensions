# Bridge for Substance 3D Painter

Use Adobe Substance 3D Painter to paint a model from desktop Studio, or let the assistant texture it in one go. The bridge works with GLB models and runs on your own computer.

1. Install Substance 3D Painter 10.0 or newer from Adobe or Steam, and sign in to it once so it opens without asking.
2. In Customize, add Bridge for Substance 3D Painter and review its access to your game and the app. If Studio cannot find Painter, choose your installed program there. If Studio cannot add the plugin at all, update Studio first: the bridge needs a recent release.
3. Switch the plugin on for the game.
4. In Assets or Objects, choose the model you want to paint. It needs a UV map. If it has none, unwrap it first, for example with Bridge for Blender.

[Paint in Substance Painter](edit.md) opens the model in a Painter window. Paint with any brush, layer, smart material or mask, and each save sends the maps back. Ask the assistant to [texture a model in one go](texture.md) with a smart material such as rusty steel, or with a plain colour. Each update changes every use of that model as one change you can undo. Duplicate the asset first if you need a variant.

Painter starts from blank maps: the textures a model already had in Studio are replaced by what you paint. Each material of the model is one texture set in Painter, named after it.

On Linux, use **Paint in Substance Painter**. Texturing in one go needs a screen, which Studio does not give a hidden program there yet.

The plugin and Painter run only in desktop Studio. Keep a backup of important projects. See the [changes](changes.md) and the [tool reference](REFERENCE.md).

Adobe Substance 3D Painter is made and sold by Adobe. This plugin is made by Cashel. It is not made, endorsed or supported by Adobe, and it includes no part of Painter.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the crate in Substance Painter."
- "Make the crate rusty steel."
- "Paint the ball a plain glossy red."
