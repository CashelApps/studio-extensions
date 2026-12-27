# Build layers in Krita

Ask the assistant to build a picture up from others, such as "put moss over the stone, and darken it a little". The background tool keeps the picture at the bottom and adds layers over it. Each shows another picture of the game or one colour, with its own blend, opacity and place. The flat result goes into the same asset, where Undo reverses the change.

The layers stay on this computer, so a later call can change one by its name: turn the moss down, move a badge or take a layer out. After one Undo, the next call goes on from the layers as they were before it. If the picture changes some other way, such as a new file, the next call starts again from the picture as it is. The answer says when either happens. The tool keeps only the layers of its last two calls, so once it has started again, one more call removes the older layers for good.

- `layers` lists what to add or change, the lowest first. A new `name` adds a layer on top, and a name used before changes that layer. What you leave out stays as it was.
- A layer shows an `asset` or a `colour`, such as `#3a5f2c`. List each picture it shows in `assets` too. Those pictures stay as they are.
- `blend` is `normal`, `multiply`, `screen`, `overlay`, `add`, `darken`, `lighten`, `soft_light`, `hard_light`, `dodge`, `burn`, `difference`, `colour`, `hue` or `saturation`. `opacity` goes from 0 to 1.
- `x` and `y` place the layer's top left corner, in pixels from the picture's. `width` and `height` draw its `asset` at another size; give one alone to keep its shape. `pixel_art` keeps hard edges when the size changes. Name the `asset` in the same call as these three, also for a layer that shows it already.
- `inside` shows the layer only where the picture under it is solid, so a colour stays on a sprite and off its background. It is on for a new colour and off for a new picture.
- `remove` takes a layer out.

A picture holds up to 32 layers. They are the tool's own: Edit in Krita opens the flat picture.

```cashel-call
{
  "tool": "layer_picture",
  "arguments": {
    "asset": "stone_wall",
    "assets": ["moss"],
    "layers": [
      { "name": "Shade", "colour": "#20303a", "blend": "multiply", "opacity": 0.4 },
      { "name": "Moss", "asset": "moss", "opacity": 0.8 }
    ]
  },
  "socket": "assistant.commands",
  "expect": { "says": "from the bottom up" }
}
```
