# Clean up in Maya

Choose **Clean up in Maya** on a model. Maya cleans it in the background, and the result replaces the same Studio asset in one undoable change.

- **Weld** joins points closer than this many metres with Maya's Merge Vertices. The default 0.0001 joins only points that sit on top of each other. Skinned meshes are never joined, so their weights stay as they were. Use 0 to join none.
- **Prune** drops skin weights smaller than this and shares each point's weight out again. The default 0.01 removes weights too small to see. Use 0 to keep them all.

The bridge also deletes empty groups that hold nothing and move nothing, and names them in its answer. An empty point under a bone stays, since games often hang a sword or a hat on one. If your game uses a point that went, Undo in Studio brings it back. The bridge also drops triangles with no area and points that no triangle uses. It reports the triangle and point counts before and after. A model that needs none of it is left as it is.

```cashel-call
{
  "tool": "clean_up_model",
  "arguments": { "asset": "crate" },
  "socket": "assistant.commands",
  "expect": { "says": "clean" }
}
```
