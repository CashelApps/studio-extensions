# Changes

## 1.1.3

- Reads the game's files with the Studio's own JSON reader. A scene with a very long line in it can now be styled.
- Skin and other materials that let light soak in leave those settings off while they are toon, and get them back when the look comes off.
- Needs a Studio with version 10 of its plugin calls.

## 1.1.2

- A material with a pearl colour shift or its own clear coat pictures leaves those settings off while it is toon, and gets them back when the look comes off.

## 1.1.1

- Both Apply and Take Off stop before changing a shader with unrecognised contents, even if its name matches a bundled shader.

- Applying or removing a look leaves the builder's similarly named paints in place.
- Outlines can be removed even when the look added no shader. Changing looks preserves manual outline edits for later restoration.
- Existing material backups take priority when storage fills. Long frame reports end on a whole character.

## 1.1.0

- A new popup made with the Studio's newest parts: its pages are in a sidebar, Looks and Make your own.
- Each look's card shows what makes it, such as its bands and lines.
- Make your own puts the settings, folded into Light, Lines and Colour, beside the live preview.
- Docs for every page, with an example of each tool.

## 1.0.0

- The first version: six looks, your own mix, the live preview, the frame cost and taking the look off.
