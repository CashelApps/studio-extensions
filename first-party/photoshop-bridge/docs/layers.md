# Export layers as sprites

Build a character, prop or interface in layers with [Edit in Photoshop](edit.md), give each part its own top layer or group, and save. Then ask the assistant to export some of those layers as separate sprites. Each named layer or group fills one picture asset, so the parts can move or be swapped in the game.

The assistant first makes a copy of the picture for each sprite, then names the picture that holds the layers as **asset**, the copies to fill as **assets** and one layer name for each copy as **layers**, in the same order. Photoshop works on its own copy of your working file, showing one layer at a time, so your file is never changed. Studio brings every sprite back as one change you can undo.

- Only layers and groups at the top of the Layers panel can be named. To export a part inside a group, move it out or name the whole group. Names match whatever the letter case, and each name must be used once.
- Each sprite is the whole picture's size, so the parts line up when placed at the same spot. Ask for **trim** to cut each sprite to the edges of what it shows instead.
- The working file must match the picture in Studio and be saved. If the picture changed in Studio, choose **Edit in Photoshop** again first.

```cashel-call
{
  "tool": "export_layers",
  "arguments": { "asset": "hero", "assets": ["hero_body", "hero_hat"], "layers": ["Body", "Hat"] },
  "expect": { "says": "Exported" }
}
```
