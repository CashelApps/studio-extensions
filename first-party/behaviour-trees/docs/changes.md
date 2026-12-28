# Changes

## 1.2.1

- A 3D enemy that moves on its own faces the way it walks and turns towards its target when its tree asks it to face them.

## 1.2.0

- Hurt through the engine's one shared hit, `game.damage` (engine #6652): what a target wears and its armour take their shares, safe time holds, and a hit that takes the last of its health takes it out as every other hit does.
- Turn on whoever landed any hit, a weapon's, a touch, a creature's blow or a script's, from the one `damaged` event every hit raises. Needs script API 203.

## 1.1.2

- Reads a character's tree brain with the Studio's own JSON reader. A character whose object takes more than 2,000 lines in its scene file can now have its tree changed.
- Making an enemy or giving an object a tree brings the plugin's parts into the game by itself, in the same change.
- Needs a Studio with version 10 of its plugin calls.

## 1.1.1

- Keep the editor and diagram on the same tree. Report empty trees and unexpected symbols safely.
- Check share values, repetition counts, component names, outline depth and distance order before applying a tree.
- Cap generated run speeds at 100 and use the player's scene when the game index identifies it.
- Keep the last actual sighting for searches. Stop movement when a target disappears and ignore malformed noise coordinates.
- Stop if an existing brain cannot be read safely.

## 1.1.0

- A new popup made with the Studio's newest parts: its pages are in a sidebar, Make an enemy, Write a tree and Words.
- Make an enemy shows the brains as a list beside the object it goes on.
- Write a tree shows the tree beside its drawing, each node marked by its kind: branch, wrapper, condition or action.
- Docs for every page, with an example of each tool.

## 1.0.0

- The first version: ready-made brains, written trees, the tree check and the words list.
