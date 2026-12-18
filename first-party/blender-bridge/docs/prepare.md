# Prepare a model

Choose a self-contained GLB in Assets or an object that uses it. Try a duplicate first. Each job runs in the background, and Studio replaces the same asset wherever the game uses it. Undo reverses that job. For several models at once, see [folder jobs](folders.md).

## Retopologise in Blender

QuadriFlow rebuilds a static mesh using more evenly distributed faces. Choose a target per mesh from 20 to 200,000 faces. The default is 2,000. The result is approximate, and GLB turns the faces into triangles. Start with a closed mesh with consistent normals and one material per mesh. Small features, seams and texture alignment can change. Models with bones, animation, shape keys or vertex groups need manual editing.

```cashel-call
{
  "tool": "retopologise_model",
  "arguments": { "asset": "rock", "faces": 800 },
  "socket": "assistant.commands",
  "expect": { "says": "QuadriFlow" }
}
```

## Unwrap in Blender

Smart UV Project lays out surfaces for painting. It replaces the active UV layout on each mesh, so check existing textures. Use a larger margin to separate neighbouring pieces. Choose 0 to 0.2, with 0.02 as the default.

```cashel-call
{
  "tool": "unwrap_model",
  "arguments": { "asset": "rock", "margin": 0.04 },
  "socket": "assistant.commands",
  "expect": { "says": "Unwrapped" }
}
```

## Rig in Blender

For a flexible prop such as a tail, bind a static model to a chain along its longest axis. Choose 1 to 64 connected bones. The default is 3. Check how it bends before animating. Use [Edit in Blender](edit.md) for a character skeleton or a model that already has bones, weights, animation or shape keys.

```cashel-call
{
  "tool": "rig_model",
  "arguments": { "asset": "tail", "bones": 6 },
  "socket": "assistant.commands",
  "expect": { "says": "Rigged" }
}
```

## Bake shading in Blender

Bake soft contact shadows into an embedded ambient occlusion map per mesh. This uses Cycles on the CPU and needs a spare UV channel. Start with at most one existing UV channel per mesh. Choose a square size from 64 to 2,048 pixels, with 512 as the default. Keep the sum of all map areas for a model at or below 16,777,216 pixels. Smaller maps take less space and lose finer details.

```cashel-call
{
  "tool": "bake_model",
  "arguments": { "asset": "rock", "size": 512 },
  "socket": "assistant.commands",
  "expect": { "says": "Baked" }
}
```
