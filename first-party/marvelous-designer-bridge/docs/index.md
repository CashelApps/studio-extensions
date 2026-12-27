# Bridge for Marvelous Designer

Use your own Marvelous Designer with desktop Studio to make clothes for a game's character. The bridge works with self-contained GLB characters. Include the textures and buffers in the file.

1. Get Marvelous Designer 2025 or newer from [marvelousdesigner.com](https://www.marvelousdesigner.com/). You need your own licence.
2. In Customize, add Bridge for Marvelous Designer and review its access to your game and the editor. If Studio cannot find Marvelous Designer, choose your installed program there.
3. Switch the plugin on for the game.
4. Choose a character in Assets or an object that uses it in Objects. Every object using that model gets the clothes. Duplicate the asset first if you need a variant.

Marvelous Designer has no way to run a script by itself, so every job opens it with the bridge's script loaded. Open **Python Editor** if it isn't showing and press **Run**. If the script isn't loaded, open `run.py` from the plugin's `marvelous` folder in the Python Editor. You can also add `run.py` once in **Plug-in Manager** and run it from the **Plugins** menu.

[Dress in Marvelous Designer](dress.md) needs two presses: one to bring the character in, one to send the clothes. [Drape clothes](drape.md) and [Change fabric](fabric.md) need one press each.

See [changes](changes.md) and the [tool reference](REFERENCE.md).

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the hero in Marvelous Designer so I can make a coat."
- "Drape the hero's clothes again, with 300 steps."
- "Make the hero's jacket dark blue denim."

Each of these opens Marvelous Designer. You then press **Run** there.
