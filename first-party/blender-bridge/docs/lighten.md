# Make lighter in Blender

Choose **Make lighter in Blender** on a model. Blender runs Decimate in the background. The result replaces the same Studio asset in one undoable change.

**Keep** is the fraction of triangles to aim for, from 0.02 to 1. The default 0.5 targets half. A 40,000-triangle rock at 0.25 targets about 10,000. The bridge reports measured counts. A value of 1, an empty mesh or no reduction leaves the original in place.

Start with a duplicate for intricate models. Compare the outline, seams, surface shading, textures and any motion at the distance players see them. Thin edges and joints can change. If the result loses detail, undo the change before trying a higher fraction.

Automatic reduction stops on models with shape keys to protect expressions and other morphs. Work on a separate copy in Blender for those. The background tool has a five-minute limit.

```cashel-call
{
  "tool": "lighten_model",
  "arguments": { "asset": "rock", "keep": 0.25 },
  "socket": "assistant.commands",
  "expect": { "says": "triangles" }
}
```
