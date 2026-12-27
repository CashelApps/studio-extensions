# Change a material's sliders

Ask the assistant to change a model's Designer material, for example "make the crate's material rougher" or "tint the barrel dark brown". The assistant reads the sliders with `list_material_inputs`, then sets them with `render_material`. Designer opens, sets the sliders, computes the maps, puts them on the model, saves the package with the new values and closes. The model comes back as one change you can undo.

Undo in Studio brings back the model, not the material's values. So each change first keeps a copy of the package beside it, with `-previous-` in its filename. To go back, open that copy in Designer. The copies are in the game's work folder, and you can delete the ones you don't need.

If you still have the material open in Designer, or save it there while the job runs, the job says so and changes nothing. Close it there first.

The job opens a Designer window of its own and closes it when it is done. Don't work in that window.

- Sliders are the graph's own inputs, the ones its parameter panel shows. A plain graph has none: build the graph in Designer first, and expose the settings you want the assistant to reach as inputs.
- `inputs` names each slider by its input name, with a number, true or false, text, a colour as `#RRGGBB`, or a list of numbers.
- `size` is each map's width and height: 1024 pixels unless given. Use 512 or less for small or pixel-art games. The size is saved into the package's graph with the sliders, so the next save from Designer makes maps of that size too.

The job has ten minutes. A model with no material yet gets the plain one, so the next **Make material in Substance Designer** carries on from it.

To see the sliders and the maps the graph gives, without changing anything:

```cashel-call
{
  "tool": "list_material_inputs",
  "arguments": { "asset": "crate" },
  "expect": { "says": "maps:" }
}
```

To make the maps again at half the usual size:

```cashel-call
{
  "tool": "render_material",
  "arguments": { "asset": "crate", "size": 512 },
  "expect": { "says": "Rendered" }
}
```
