# Texture a model in one go

Ask the assistant to texture a model in Substance 3D Painter, for example "make the crate look like painted worn steel" or "make the barrel plain dark brown wood colour, quite rough". Painter opens, makes a new project on the model, bakes the maps that smart materials read, lays one material on every texture set, exports and closes. The model comes back with the maps on its materials, as one change you can undo.

- With `smart_material`, Painter lays that smart material from its own shelf. Give its name as Painter's shelf shows it, or one word of it: when several names hold that word, the answer lists them so you can pick one, and when none does, it says so. Painter's own materials and those you added to Painter both work.
- Without it, Painter lays a plain fill of `base_colour`, `roughness` and `metallic`.
- `bake` is on unless turned off. Smart materials look much better with baked maps; a plain fill does not need them, and leaving it off is quicker.
- `size` is each map's width and height: 2048 pixels unless given. Use 1024 or less for small or pixel-art games.

If you still have the model's project open in Painter, the job says so and changes nothing. Close it there first.

The job opens a Painter window of its own and closes it when it is done. Don't work in that window. If you open another project in it, the job stops and changes nothing, and anything you hadn't saved in that project is kept as a copy in the game's work folder. The job has ten minutes. The project is kept, so **Paint in Substance Painter** on the model carries on from what the job made. A project from before is kept beside it with `-previous-` in its filename.

```cashel-call
{
  "tool": "texture_model",
  "arguments": { "asset": "crate", "base_colour": "#6E5A44", "roughness": 0.7, "bake": false, "size": 1024 },
  "expect": { "says": "textured with" }
}
```
