# Make material in Substance Designer

Choose **Make material in Substance Designer** on a model in Assets or on an object that uses it. Designer opens the model's material package with its graph. The first time, the package holds a plain graph: grey, half rough, not metal, flat. Build any graph in it, then save with Ctrl+S or Cmd+S. Each save computes the graph and sends the model to Studio with its maps on every material, and Studio updates the same asset. Undo in Studio reverses that game change.

- The bridge reads the graph's outputs by their usage: baseColor, roughness, metallic, normal, ambientOcclusion and emissive. An output with no usage counts by its identifier or label. The graph needs a base colour output; the rest are optional.
- Give every output one size. Studio gets 8-bit PNG maps: colour (keeping the graph's alpha, which shows as see-through only on a model whose material is already set to see-through), one picture packing ambient occlusion, roughness and metal, the normal map, and glow.
- Designer's graphs make DirectX normal maps. A graph that makes OpenGL ones needs `normal_format` set to `opengl`.
- Keep one graph in the package, or say which one with `material`.
- **Save As** to another filename makes a separate copy, which Studio leaves alone. Save the original package again to carry on sending changes.
- The package is kept whatever happens to the model's shape, since a material doesn't depend on it.

Studio starts a separate Designer for this, even if Designer is already open.

## Avoid overwriting newer edits

Work on one model's material in one window at a time. If it is still open in another Designer window, the bridge says so and opens nothing.

Avoid changing the model with another tool in Studio while Designer has its material open. If you do, Studio refuses the next save from Designer, says so, and keeps the newer model in the game. Your material is safe in the Designer package. Close Designer and open the material again from Studio, then save it to put its maps on the newer model.

```cashel-call
{
  "tool": "edit_in_designer",
  "arguments": { "asset": "crate" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
