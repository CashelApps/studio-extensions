# Animate a sprite with Spine

Use your own licensed [Spine editor](https://esotericsoftware.com/) and art you have the right to use. Desktop Studio runs the reader with [Python 3.10 or newer](https://www.python.org/downloads/). It needs no extra Python packages. In Customize, add Bridge for Spine, review the Python program and file access, and enable the plugin for your game. If Studio cannot find Python, select your installed Python executable there.

Start with a **PNG used by a placed 2D sprite**. Every sprite using that picture will get the same new rig and starting animation, and every use of the picture will show its new artwork. For one character only, duplicate the picture and assign the copy to that character first.

## Watch an artist's exports

1. In Assets, choose the picture and select **Watch Spine exports**. Copy the folder path Studio reports. Wait for `WATCHING.txt` to appear. Keep the game open.
2. Open Spine separately. For a new project, copy `Studio Source.png` from that folder to your project's images folder. Name the skeleton after the **picture ID**, such as `kite`. Attach the art, place it relative to the game object's centre at the skeleton origin and animate a bone. Save your project separately.
3. Export standard **JSON** with animations into the folder Studio gave you. For `kite`, use `kite.json`, `kite.png` and, for packed art, `kite.atlas`. Pack all regions onto **one PNG page** with straight alpha. Turn off image rotation, whitespace stripping and indexes. For a single unpacked image, copy it there as `kite.png` and omit the atlas. When transferring files separately, put the JSON in last.
4. Check `Status.txt` in that folder, then verify the correct skin and movement in Studio. Edit a key in Spine and export again. The same sprite should move differently. **Undo** in Studio reverses one accepted change and leaves the artist's files alone.

Watching skips pre-existing exports. After the first new JSON, a delayed PNG or atlas also refreshes the sprite. For one undo per export, finish the artwork and atlas first and write the JSON last, or stop watching and use Import once after all files are ready. To stop, delete `WATCHING.txt`. A new watch replaces the previous watch for this picture. Each watch lasts at most eight hours and ends when Studio closes. If Studio stopped by itself, delete `WATCHING.txt` or start a new watch. Closing the Spine editor alone leaves the watch on.

## Import once or switch skins

**Import Spine export** stops the watch and reads the latest files in that picture's folder immediately. Use it after you finish exporting, or to choose a different skin or animation from the same files. Start a new watch if you want further updates.

Both tools take the same options. The assistant can call `import_spine` or `watch_spine` with, for example, `{"asset":"kite","skin":"red","animation":"flap","pixels_per_tile":100}`.

- Use exact names, including capitals. By default you get the `default` skin if exported, otherwise the first skin. Missing attachments fall back to the default skin.
- One skin comes in at a time, with all supported animations. By default the first exported animation starts playing. Clips loop.
- A 200-pixel rig is two tiles tall at 100 pixels per tile. Choose 1 to 10,000 to match the game.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Watch the kite for new Spine exports."
- "Bring in the kite's red skin and play its flap animation."
- "Make the kite two tiles tall."

## Check an export

- Use Spine 3.8 or 4.x standard JSON with a visible setup pose. Use up to 256 skins, 256 bones, 4,096 slots with at most 64 visible, 4,096 vertices and 8,192 triangles. Each mesh vertex may follow up to four bones. Use 1 to 32 English letters, digits, spaces, dots, underscores or hyphens for each bone, slot and animation name.
- Export regions or ordinary meshes with normal blending and white tint. Transparency is supported. Unlink linked meshes. Remove shear, constraints, special inheritance and skin-specific bones in a copy of the project.
- Include 1 to 64 animations of at most one hour each. Use bone rotation, translation and scale. You can key just one axis. If you key both axes separately, give them matching timing and curves. Keep to 512 keyframes per converted clip. Linear, stepped and matching Bézier curves work. Simplify separate axis curves. Bake slot changes, draw-order changes, events and mesh deformation into suitable artwork or bone keys before exporting.
- Use at most 2 MiB of JSON and 1 MiB of atlas text. Keep each PNG under 12 MiB, up to 32,767 pixels on either side and 67,108,864 pixels in total. The converted rig must fit 256 KiB and the whole encoded import must fit 16 MiB. Reduce the texture size or simplify keys if needed.
- If a watch stops updating, check the folder and `Status.txt`. Use **Import Spine export** for a direct check. If another edit changed the sprite in Studio, check which version you want before importing again.

Use a dedicated local folder with regular files. Each run writes `Studio Source.png` again, so don't paint on that copy. The bridge also manages `Status.txt` and `WATCHING.txt`. Store your project and original artwork elsewhere. The PNG copy and exports can remain on this computer after the watch stops.

See [changes](changes.md) and the [tool reference](REFERENCE.md).

## Try both tools

The asset button supplies the selected ID. Use the assistant for optional settings. When calling the assistant tool, also supply the open game's ID as `game`. An assistant watch lasts only for its active game request. Start the watch from Assets for a longer session.

```cashel-call
{
  "tool": "watch_spine",
  "arguments": {
    "asset": "kite"
  },
  "socket": "tab.assets.item",
  "expect": {
    "says": "Started"
  }
}
```

```cashel-call
{
  "tool": "import_spine",
  "arguments": {
    "asset": "kite"
  },
  "socket": "tab.assets.item",
  "expect": {
    "says": "Read the Spine"
  }
}
```
