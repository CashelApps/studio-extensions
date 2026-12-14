---
name: blender-bridge
description: Help an artist edit a Studio GLB in Blender, reduce triangles with Decimate, or check a lighter model for visible and animation changes.
---

# Blender Bridge

Use this desktop plugin for an existing model when the artist wants to work in Blender or reduce geometry. It requires Blender 4.2 or newer, approval in Customize and the plugin switched on for this game. If Studio cannot find Blender, explain how to choose the installed program there. Never install software or bypass consent.

Read the asset list or the selected object's model binding to find the exact model ID. Confirm which model to use if ambiguous. Every instance shares the result. For a variant, work on a duplicate. The tool takes a self-contained GLB with embedded textures and buffers. Studio may restrict export of starter models. Respect that restriction.

## Reduce geometry

Call `lighten_model` only when the artist wants to simplify the mesh. Use the fraction to **keep**, from 0.02 to 1. An asset button already supplies the model context.

- To cut a rock from 40,000 triangles to about 10,000, use `{"asset":"rock","keep":0.25}`. The actual result depends on the mesh. For an unspecified first pass, the default is 0.5.
- To remove 20 percent of a prop's triangles, use `{"asset":"prop","keep":0.8}`. A value of 1 leaves the original alone.
- Models with shape keys need manual work on a separate copy. Do not remove facial expressions or other morphs to force a reduction. The hidden job stops after five minutes.

Report the measured counts and whether Studio accepted the update. Inspect silhouettes, thin edges, seams, normals, textures, rigged joints and animation at gameplay distance. For a performance goal, compare frame rates in the same scene. If quality suffers, undo the change before retrying with a higher fraction.

## Open an artist session

Use one model per call. When an asset button supplies the model, omit the `asset` argument. Never reduce or replace it in Studio or open another linked window while the artist is editing.

Only open a window when the artist wants to edit personally. Choose **Edit in Blender**, or use `edit_in_blender` with `{"asset":"rock"}` when available. Keep all intended parts inside the original linked collection and reference objects outside it. A duplicate linked collection prevents export. For collections with shape keys, modifiers remain unapplied during GLB export.

Save the original Blender file to send the collection back. Close Blender to finish. Studio Undo reverses a game update and leaves the Blender file alone.

An older window can overwrite newer Studio edits. If Studio or another window changed the model, stop saving the linked file. Use **Save As** to a different filename, close the session and reopen the current model from Studio. Reconcile edits from the separate copy.
