# Changes

## 1.0.1

- Added Figma's logo beside the plugin's name.
- Making a screen now says what its layers send the game and when they show.
- Fixed an update not saying so when a layer's long instructions changed near their end, or when a layer past the first 64 with instructions changed.

## 1.0.0

- Added making a game screen from a Figma frame: layers become HTML, CSS and SVG kept to Figma's constraints and auto layout, with fills, gradients, strokes, corners, shadows, blurs, text styles and vector shapes, and pictures inside the screen while they fit.
- Added updating linked screens from Figma in one undoable change, asking Figma first whether each file changed, and leaving a screen changed in the Studio alone unless told to write over it.
- Added screen words in layer names, such as `[@click=start]`, `[v-if="lives > 0"]` and `[asset=logo]`.
- Added listing a file's frames, listing linked screens and unlinking one.
