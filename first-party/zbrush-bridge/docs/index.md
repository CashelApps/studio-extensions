# Sculpt a prop and bring the detail back

Use your own desktop ZBrush 2026.1 or later on macOS or Windows and Blender 4.2 or later with Cycles, OBJ and glTF support. Your ZBrush licence must allow your intended use. The iPad edition cannot run these scripts.

In Customize, check both program paths, approve the plugin if you trust it and enable it for this game. If either program is missing, choose its installed executable. Keep a separate copy of your project and your ZBrush work.

## Start with a copy

1. Duplicate one static, unpainted GLB asset. Changing it affects every object using that asset. Use a self-contained triangle mesh without animation, skinning, morph targets or required extensions. The bridge flattens the active scene into one shape. It leaves out materials, paint, UVs and the node hierarchy.
2. Save your work and start with ZBrush closed: bringing in a model can replace the tool you have selected in a window that is already open. ZBrush asks you before the model comes in, so choose Cancel if anything there isn't saved. Select **Sculpt in ZBrush** in Assets or Objects. The bridge opens the last matching saved geometry or sends the current model, and says which. Place the imported tool on the canvas, enter Edit mode and sculpt by hand on that subtool. Keep the whole mesh visible.
3. Check ZBrush's OBJ import and export settings on an asymmetric test model before detailed edits. Keep the same axis conventions, flips, scale and offsets on both sides. A mismatch can mirror, rotate or move the result. Leave the tool's scale and offset settings alone after import.
4. Save your ZBrush project separately. Choose **ZScript → Keep sculpt for bake** to keep a local copy of the active subtool's triangles and quads. This leaves the game unchanged. Close ZBrush and select the same Studio model.

## Choose a result

- **Reduce and bake sculpt** aims to keep a quarter of the sculpt's triangles by default. It unwraps new UVs and bakes a tangent-space normal map for fine detail and an occlusion map for recessed areas.
- **Remesh and bake sculpt** first rebuilds a closed solid. Use it to repair uneven topology. Thin or open parts can disappear. More cells preserve smaller shapes and take more time. The reduction and maps follow.
- **Export full sculpt** brings the full geometry back without maps. For a live full-resolution update from ZBrush, use **ZScript → Send full sculpt**. This also keeps the sculpt for baking. Saving an ordinary ZBrush project alone has no effect on Studio.

A successful return replaces the same model in one undoable change. Inspect orientation, silhouette, UV seams and shadows at game distance. If details bleed across folds, undo and keep more triangles. Undo in Studio leaves the local sculpt alone.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Open the rock in ZBrush."
- "I've kept the sculpt and closed ZBrush. Bring it back with a quarter of its triangles and its detail in the maps."
- "Bring back the full sculpt."

## Limits and recovery

- Use one editing window per model. Keep the game open. If the Studio model changes elsewhere, close the older session, then reopen the current model. A different GLB requires its own sculpt. Reopen after an external edit or a return that resized textures.
- The bridge accepts GLBs up to 192 MiB and up to two million triangles after splitting quads. Hidden Blender jobs stop after ten minutes. Try smaller maps or a less dense sculpt if a job runs out of time.
- The work area keeps up to two geometry copies per model. Only the latest matching geometry reopens. If the model has changed in the game since, the game's model opens and the bridge says that your kept sculpt was left out; keeping two new sculpts removes it. The copies stay on your computer until you delete them. Subdivision levels, masks and layers stay in your separate ZBrush project. Keep that file for recovery.

## Examples

Open the rock for the artist.

```cashel-call
{
  "tool": "sculpt_in_zbrush",
  "arguments": { "asset": "rock" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```

Once the artist has kept the sculpt and closed ZBrush, choose one of the following finishes. For a lighter rock, keep about a quarter of its triangles.

```cashel-call
{
  "tool": "decimate_sculpt",
  "arguments": { "asset": "rock", "keep": 0.25, "resolution": 512 },
  "socket": "assistant.commands",
  "expect": { "says": "normal and occlusion maps" }
}
```

For a solid shape that needs new topology, try 64 cells across the longest dimension.

```cashel-call
{
  "tool": "remesh_sculpt",
  "arguments": { "asset": "rock", "cells": 64, "keep": 0.4, "resolution": 512 },
  "socket": "assistant.commands",
  "expect": { "says": "normal and occlusion maps" }
}
```

For the full shape without any detail maps, export the dense mesh.

```cashel-call
{
  "tool": "export_sculpt",
  "arguments": { "asset": "rock" },
  "socket": "assistant.commands",
  "expect": { "says": "Full sculpt exported" }
}
```
