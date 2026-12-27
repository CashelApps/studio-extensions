---
name: zbrush-bridge
description: Help an artist sculpt a static prop in ZBrush and return a lighter model with normal and occlusion maps from Blender.
---

# Bridge for ZBrush

Use the installed desktop plugin for an existing static model. The person needs ZBrush 2026.1 or later on Mac or Windows and Blender 4.2 or later with Cycles. Ask them to verify both paths and approve the plugin in Customize. Never install software or grant permissions for them.

Find the exact model asset ID. Confirm which asset to use when ambiguous. Every instance updates. Start with a duplicate to protect the original materials, UVs and paint. This is a geometry-only exchange for a single self-contained GLB with ordinary triangles. Avoid rigs, animation, shape keys, required extensions and models exceeding 192 MiB or two million triangles.

## Artist step

Open a window only when the person wants to sculpt. Use `sculpt_in_zbrush` with `{"asset":"rock"}` or the Sculpt in ZBrush button. A button on a model supplies the asset. Before you call it, ask them to save their work and close ZBrush: the model can replace the tool selected in an open window. ZBrush asks once more before it brings the model in. Check import and export axis flips and scale on an asymmetric test shape.

Let the person place the imported tool, enter Edit mode and sculpt by hand. Keep the original subtool active and the whole mesh visible. Ask them to save a separate project, then use **ZScript → Keep sculpt for bake** and close the window. Wait for confirmation before finishing the same model. **Send full sculpt** immediately replaces the Studio model with the dense geometry. Ordinary ZBrush project saves stay separate.

## Finish in Studio

- Use `decimate_sculpt` with `{"asset":"rock","keep":0.25,"resolution":512}` for a lighter mesh with fresh UVs and baked normal and occlusion maps. Keep is the fraction to retain, from 0.02 to 0.95. Choose 128, 256, 512, 1024 or 2048 pixels per map edge.
- Use `remesh_sculpt` with the same arguments and optional `cells` from 16 to 128, default 64, for a closed solid needing new topology. Thin features may disappear. Larger values preserve smaller shapes and cost more time.
- Use `export_sculpt` with `{"asset":"rock"}` only when the person wants all the saved geometry with no maps.

Report the measured triangle counts, map size and whether Studio accepted the update. Check orientation, scale, silhouette, seams and shadows. Undo before retrying with a higher keep fraction. If the sculpt no longer matches, reopen the current Studio model and let the person reconcile their separate project. Never substitute another asset or an older window.
