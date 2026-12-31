# Changes

## 1.0.1

- Added Figma's logo beside the plugin's name.
- Making a screen now says what its layers send the game and when they show.
- Fixed an update not saying so when a layer's long instructions changed near their end, or when a layer past the first 64 with instructions changed.
- Fixed an update leaving out screens past the eighth when it listed what layers send the game.
- Fixed a small design that repeats one outline or text style many times using up the computer's memory. It is refused as too large as soon as it passes the 128 KB a game screen holds.

## 1.0.0

- Added making a game screen from a Figma frame: layers become HTML, CSS and SVG kept to Figma's constraints and auto layout, with fills, gradients, strokes, corners, shadows, blurs, text styles and vector shapes, and pictures inside the screen while they fit.
- Added updating linked screens from Figma in one undoable change, asking Figma first whether each file changed, and leaving a screen changed in the Studio alone unless told to write over it.
- Added screen words in layer names, such as `[@click=start]`, `[v-if="lives > 0"]` and `[asset=logo]`.
- Added listing a file's frames, listing linked screens and unlinking one.
