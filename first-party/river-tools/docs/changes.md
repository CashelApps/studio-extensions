# Changes

## 1.4.0

- Rivers in 2D and tile games: draw one over a tile map, or let the assistant give its path, and it is laid in the game's own water tiles with its shore beside it, as one change one Undo takes back.
- Its water and shore tiles can join up at their edges, from a tile set of 16 or 47 tiles.
- Its current follows the river's bends, carries what swims, and can be read by the game's scripts.
- It works seen from above, and from the side, where solid ground is dug out and the water stays level.
- A new page in the popup, Draw in tiles, with its own preview, and a check for where the river is dry, blocked, hidden, past the map's edge or spilling.
- A new behaviour, Floats along, carries a leaf, a log or an empty boat down a 2D river.

## 1.3.0

- A new page in the popup, Find rivers: the whole scene with an arrow along each river the land would make, and a button to carve each.
- The assistant finds the same rivers with a new tool, `find_rivers`, and carves one with `carve_river`'s `river`.
- Arrows along the river on the Draw a river stage show which way its water runs.
- A check of its own after each change the assistant makes: it says where a change left the carved river running uphill.
- How much foam a river has is a knob the assistant can try and time (`foam_amount`, from 0 to 1).
- The check reads the way the carved river really took, and lists what it finds from the spring down.

## 1.2.0

- The River brush on the game window's tool strip (Shift+R): drag over the land in the game window and the river's line, its banks and the way it runs show as you drag; let go and it is carved, as one change one Undo takes back.
- The assistant draws the same river by giving the same stroke as `pointer`.
- A new page in the popup, Shape the bed: drag handles on the river cut across to set its width, depth and banks, see the ground along the river below it, and carve.
- The check can answer the ground's height all along the river (`profile`), and says how far along each place it finds is.

## 1.1.1

- The stage uses the last river stroke and the terrain under that stroke.
- A failed carve leaves flow, foam and the previous river's path alone.
- The check flags incomplete ground samples and rejects a line drawn in one place.

## 1.1.0

- A new popup made with the Studio's newest parts: its pages are in a sidebar, Draw a river and Check.
- Draw a river puts the stage beside the river's settings.
- Check shows a banner and a table of each place the water would run uphill or fall, and its count shows in the sidebar.
- A check no longer puts the settings back to where they started.
- Docs for every page, with an example of each tool.

## 1.0.0

- The first version: drawing and carving rivers, the foam shader, the drift behaviour and the downhill check.
