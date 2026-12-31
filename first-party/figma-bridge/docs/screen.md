# Make a screen from Figma

In Figma, right-click the frame of a menu, HUD or shop, choose **Copy/Paste as**, then **Copy link to selection**. In the Screens tab's Figma section, paste the link, give the screen an id if you want one, and press **Make screen from Figma**. The bridge reads the frame, writes the screen and keeps it linked to the frame, as one change that Undo takes back.

- `screen` is the screen's id in the game. `hud`, `start`, `pause` and `game-over` are the screens the game shows by itself; use them for a frame meant for that place. Left out, the id comes from the frame's name, so a frame called "Main menu" becomes `main-menu`.
- `fit` is `fill` (the default) or `fixed`. With `fill` the frame fills the game's window and each layer keeps to its constraints, so a score pinned to the top right stays there on any window. With `fixed` the frame keeps the size it has in Figma, in the middle of the window.
- The frame's own fill becomes the screen's background, except on `hud`, where the game shows through. `keep_background` changes that.
- `pictures` names picture assets the game already has, by the layer's name or id, such as `{"Logo": "logo"}`. Those layers draw the game's asset instead of a copy from Figma, which saves room in the screen.
- A screen of the same id that wasn't made from this frame is left alone unless you say `replace`. So is one made from this frame and changed in the Studio since.
- A link to a file with no frame in it is refused: list the file's frames with [figma_frames](links.md) and pick one.

The answer lists what the screen's layers send the game and when they show (the first eight, then how many more), the fonts the screen uses, the pictures it holds, the pictures left out for room (`left_out`) or because Figma couldn't hand them out (`missing`, often its rate limit on a free seat; make the screen again later), and any layer it couldn't draw.

```cashel-call
{
  "tool": "screen_from_figma",
  "arguments": { "link": "https://www.figma.com/design/AbCdEf0123456789/Game-UI?node-id=12-34", "screen": "start" },
  "socket": "assistant.commands",
  "expect": { "says": "screen start from Figma frame" }
}
```
