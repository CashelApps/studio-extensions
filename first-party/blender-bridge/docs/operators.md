# Use installed Blender add-ons

Choose **List Blender add-ons** on a model. Blender loads your saved preferences and lists the operators registered by your enabled add-ons. The model stays unchanged. Use `page` for the next page. If an add-on is missing, check that you have enabled it in Blender and saved your preferences. An add-on that needs an open window may only work in [Edit in Blender](edit.md).

```cashel-call
{
  "tool": "blender_operators",
  "arguments": { "asset": "rock", "page": 1 },
  "socket": "assistant.commands",
  "expect": { "says": "Blender add-ons" }
}
```

Use the listed operator ID as `operator` in the same call to inspect its settings, defaults and choices. For example, an add-on for softening corners might register `corners.soften`. The bridge can set numbers, checkboxes and single choices. Text, paths, collections and other complex settings require manual use. File selectors are blocked.

## Approve an operation yourself

Only enable add-ons you trust. Listing operators and running them both load enabled add-ons, which can read or change files and use the network. The bridge only calls an operator if you approve its ID and add-on module together. Review your approvals again when updating add-ons.

1. Find the configuration folder of the Blender version you use. In Blender's Python Console, `bpy.utils.user_resource('CONFIG')` shows it.
2. In that folder, create `cashel-operators.json`. Use a JSON object mapping each approved operator ID to the add-on module shown beside it in the listing. For example, `{"corners.soften":"corners"}`. Use real names from your listing.
3. To use **Run a Blender add-on** without typing settings in Studio, also include a `button` entry in that file. For example, `{"corners.soften":"corners","button":{"operator":"corners.soften","settings":{"steps":2}}}`. The entry must name a separately approved operator. Omit `settings` for its defaults.
4. List again and check for **approved**. The operator runs on the selected meshes in a fresh scene for each model. Check the returned GLB. An add-on may change files outside Studio, and Studio Undo cannot reverse those changes.

```cashel-call
{
  "tool": "run_blender_operator",
  "arguments": { "asset": "rock", "operator": "corners.soften", "settings": { "steps": 2 } },
  "socket": "assistant.commands",
  "expect": { "says": "Ran corners.soften" }
}
```

The example requires that operator and your approval. To revoke access, remove its entry from the local file. Leave an empty JSON object to revoke all entries.
