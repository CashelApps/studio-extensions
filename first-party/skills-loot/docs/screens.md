# Screens

The plugin writes these screens into your game:

- **The HUD**: health and bars, the hotbar with its waits, level and
  experience, lasting effects, numbers over hits, the health of foes just hit,
  the names of gear on the ground, and what was just picked up.
- **The hero screen**: what is worn, the bag, the stats, and a card for each
  item with how it compares with the one worn.
- **The skills screen**: the trees, each skill's card, and the hotbar.
- **The chest screen**: a chest and the bag side by side.
- **The class screen**: the classes to pick from.

They work with a mouse, keyboard, touch and a gamepad.

A game whose stats have nothing to do with getting hurt shows no health.

## Five looks

- **Dark fantasy**: black iron and old gold, serif titles, and two glass orbs.
- **Sci-fi**: dark glass with cyan light, bracketed corners and scan lines.
- **Storybook**: cream paper, thick ink outlines and big round buttons.
- **Pixel**: square corners, hard steps and blocky drawings.
- **Clean**: flat dark glass with one bright colour.

The page shows your own game with its hero a few levels on. Pick a look, open
the hero, the skills or only the HUD, and press **Put these in the game** once
you like it. Until then nothing is written. The look adds the fonts it needs.

## Making them yours

The screens are your game's own. Change them by hand, or ask the assistant
for a look of your own: it can set the colours, the corners and the fonts, and
leave out parts of the HUD you don't want.

A game with a minimap in the corner, or words along the bottom, needs its HUD
out of their way. Under **The HUD**, pick the corner its buttons sit in, and
raise the gauges and slots. The view follows as you change them.

A screen changed by hand is left alone when the others are written again.
Turn on **Write screens I changed by hand anew too** to replace it.

A look of your own, as the assistant asks for it:

```cashel-call
{
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" },
    { "edit": "create_object", "object": "hero", "name": "Hero", "parent": { "scene": "main" } },
    { "edit": "set_setting", "target": { "on": "object", "object": "hero", "key": "player" }, "value": 1 },
    { "edit": "replace_module", "module": "rpg_book", "source": "return { stats = { { id = \"health\", name = \"Health\", start = 80, drives = \"max_health\" } } }" }
  ],
  "tool": "add_screens",
  "arguments": { "look": "clean", "own": { "accent": "#ff7a59", "round": "0.4em" }, "leave_out": ["foes"], "hero": "hero" },
  "expect": { "changes": true, "game_has": "rpg_hero" }
}
```
