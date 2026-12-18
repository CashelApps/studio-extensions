# Paint in Substance Painter

Choose **Paint in Substance Painter** on a model in Assets, or **Paint model in Substance Painter** on an object that uses it. Painter opens the model in a new project of its own. Paint, add layers and smart materials, then save with Ctrl+S or Cmd+S. Each save sends the model to Studio with the maps you painted on its materials, and Studio updates the same asset. Undo in Studio reverses that game change.

- Every material of the model is a texture set in Painter. Keep the texture sets Painter made; one that matches no material stops the save reaching Studio.
- Studio gets 8-bit PNG maps: Base Color, a picture packing ambient occlusion, roughness and metal, the normal map with height mixed in, and Emissive when the project has that channel. A model whose material is see-through also gets Opacity in its colour map.
- Ambient occlusion comes back once you bake it in Painter's Texture Set Settings. Until then the model has no occlusion map.
- Turn off UV tiles. The bridge brings back one picture per map for each material.
- **Save As** to another filename makes a separate copy, and Painter tells you so. Save the original project again to carry on sending changes.
- The next session reopens the project while the model's shape is the same, even if its maps changed in Studio. If the model's shape changed, a fresh project starts, and the older one stays beside it with `-previous-` in its filename. Painter's own **Edit > Project Configuration** can load the new model into the older project.

Studio starts a separate Painter for this, even if Painter is already open. It uses its own plugins as well as the bridge's.

## Avoid overwriting newer edits

Paint one model in one window at a time. Avoid changing it with another tool in Studio while Painter has it open. An older project can overwrite newer maps. If Studio or another window changed the model, use **Save As** to a different filename, close the project and reopen the current model from Studio.

```cashel-call
{
  "tool": "edit_in_painter",
  "arguments": { "asset": "crate" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
