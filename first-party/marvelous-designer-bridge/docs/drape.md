# Drape clothes in Marvelous Designer

Choose **Drape clothes in Marvelous Designer** on a character you already dressed, or ask the assistant to drape its clothes. Marvelous Designer opens the saved project. Press **Run** once: the bridge simulates the clothes and sends them back as one change you can undo. Undo in Studio leaves the Marvelous Designer project as it is; the project from before is kept with `-previous-` in its name.

- `steps` is how many simulation steps to run, from 1 to 3,000. The default is 200.
- `quality` is Marvelous Designer's simulation preset: `normal`, `stable`, `accurate` (the default) or `fast`, which uses the graphics card.

A character with no saved project needs [Dress in Marvelous Designer](dress.md) first.

```cashel-call
{
  "tool": "drape_clothes",
  "arguments": { "asset": "hero", "steps": 300, "quality": "accurate" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
