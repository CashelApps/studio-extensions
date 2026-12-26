# Bridge for ZBrush

Shape a model in your own ZBrush and bring back a lighter mesh with baked surface detail. A **Reduce and bake sculpt** job takes the dense geometry saved by the artist and replaces the same Studio asset with a smaller, UV-mapped mesh. Studio starts an independently approved copy of Blender for this step.

This plugin is made by Cashel and is not made, endorsed or supported by Maxon or the Blender Foundation.

Read the [setup and workflow](docs/index.md), [changes](docs/changes.md) and [licence notice](NOTICE-cashel.zbrush-bridge.txt). Try an unpainted prop on a duplicate asset first. The model comes back with a new material.

## Source and verification

The ZBrush script uses Maxon's [Python startup support](https://developers.maxon.net/docs/zbrush/py/2026_1_0/manuals/quickstart.html) and [named file commands](https://developers.maxon.net/docs/zbrush/py/2026_1_0/examples/modeling_ex_mod_subtool_export.html). The Blender script uses background mode and [selected-to-active baking](https://docs.blender.org/manual/en/latest/render/cycles/baking.html). The bridge uses a local file exchange, with no listener, separate server, plugin installation inside the applications or screen automation.

Run `python3 scripts/test_zbrush.py` from the directory root for a simulated ZBrush session and file checks. Set `CASHEL_BLENDER` to an absolute Blender executable to include real background jobs. Check the end-to-end workflow with a licensed desktop ZBrush before release.
