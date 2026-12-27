# Bridge for Houdini

Use a Houdini Digital Asset (HDA) to generate a static mesh for a model in your game. Try a copy of a simple prop first. An accepted result replaces every use of that model in one change. Undo in Studio to restore the previous version.

## Set up Houdini

1. Install [Houdini](https://www.sidefx.com/download/) 20.5 or later with a commercial or eligible Indie licence that runs [hython](https://www.sidefx.com/docs/houdini/hom/commandline.html) and exports glTF. A job can check out a licence. Apprentice is non-commercial and can only import glTF. Education is outside this plugin's supported licences. Check [SideFX's edition comparison](https://www.sidefx.com/products/compare/) and your asset's terms before distributing results.
2. In Customize, review Bridge for Houdini's access and choose the installed **hython** program if needed. On Windows choose **hython.exe**. Enable the plugin for your game.
3. Choose a self-contained library with one geometry generator (SOP), up to 128 MiB. Use a commercial `.hda` or, with Indie, a compatible `.hdalc`. The generator can require at most one input. It should produce polygon geometry on its first output at the opening frame, without dialogs or interactive tools.

## Approve a generator

**An HDA can run code as you, even when inspected.** Review the file and its source first. Only the person who owns the computer should approve a generator. A matching digest confirms the file stayed the same after approval. Always make the digest yourself: never use one that came with a file.

Create a folder named **Cashel Houdini** in your home folder. Copy your trusted library there. Use up to 48 letters A to Z or a to z, digits, hyphens or underscores before its extension. Open a terminal in that folder and record its SHA-256 digest alongside the file. For a file named `tower.hda`, use one of these commands.

- macOS: `shasum -a 256 tower.hda > tower.hda.sha256`
- Linux: `sha256sum tower.hda > tower.hda.sha256`
- Windows PowerShell: `(Get-FileHash tower.hda -Algorithm SHA256).Hash | Set-Content tower.hda.sha256 -Encoding ascii`

Keep up to 24 approved files here. Avoid aliases and links. Review updated files before replacing the digest. Remove the digest to withdraw approval. The plugin checks a local copy before loading it. Keep referenced resources inside the asset.

## Choose a model and controls

Select a static model in Assets or an object using it in Objects. Choose **Inspect Houdini generator**. With one approved library, the button shows its supported controls. With several, it lists the filenames so you can specify one. Inspection leaves your model alone.

The following examples assume you have your own approved `tower.hda` with these controls. Use the names and ranges your generator reports. Pass `page` starting at 1 for longer lists.

```cashel-call
{
  "tool": "inspect_hda",
  "arguments": { "asset": "tower", "hda": "tower.hda" },
  "socket": "assistant.commands",
  "expect": { "says": "Controls" }
}
```

Choose **Generate model in Houdini** for the sole approved generator's defaults. To pick a file or vary its controls, ask the assistant to run the same tool. Each job starts fresh. Supply all overrides each time, up to 64. Use numbers in the displayed slider ranges, true or false for switches and quoted tokens for fixed menus. Hidden, disabled, animated, scripted and file controls are unavailable.

```cashel-call
{
  "tool": "run_hda",
  "arguments": {
    "asset": "tower",
    "hda": "tower.hda",
    "settings": { "floors": 10, "surface": "brick", "broken": true }
  },
  "socket": "assistant.commands",
  "expect": { "says": "Generated a static mesh" }
}
```

For eight floors, change `floors` to 8, keeping the other settings and the same model ID. Check the scale, origin, shading and silhouette after import. A failed job leaves the original in place.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Which Houdini generators can I use?"
- "What can I change on the tower generator?"
- "Make the tower ten floors tall in brick."

## Geometry and limits

A generator with a required input receives the model's geometry. For an optional input, request `"use_input": true`. Otherwise the model serves as the destination only. Repeating an input job processes the current model, so undo first to work from the earlier shape. Materials and textures may change. The geometry input does not preserve embedded textures. Keep a separate copy of the source art.

Use self-contained static GLB files with embedded buffers and images, up to 128 MiB. Keep jobs under five minutes. If a library fails to load, check your licence, digest and definition name. Before retrying, verify the first output and [GLB export](https://www.sidefx.com/docs/houdini/nodes/sop/rop_gltf.html) in Houdini.

See [changes](changes.md) and the [tool reference](REFERENCE.md).
