# Changes

## 1.1.1

- Added Blender's logo beside the plugin's name.
- Fixed Bake shading in Blender failing in newer versions of Blender, such as 5.2.

## 1.1.0

- Prepare up to 16 models per background call, or process a local folder into new copies.
- Rebuild topology, unwrap UVs, rig flexible props or bake ambient occlusion maps.
- List enabled Blender add-on operators and their settings, and run locally approved operations. The linked editor still opens one model at a time.

## 1.0.1

- Require exactly one model per tool call to protect linked scenes.
- Export the linked collection independently of selection. Keep Save As copies separate and preserve previous scenes after Studio changes.
- Protect shape keys, skip ineffective reductions and report measured triangle counts.
- Validate file links, embedded GLB resources and completed imports and exports. Disable automatic script execution when opening Blender.

## 1.0.0

- Added linked model editing and background triangle reduction.
