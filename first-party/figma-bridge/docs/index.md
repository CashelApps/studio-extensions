# Bridge for Figma

Design a game's menus, HUD and shops in Figma and make them the game's own screens. A screen made from a Figma frame stays linked to it: when the design changes, one update brings the change into the game as one change, which Undo in Studio takes back. The assistant uses the same tools as the buttons.

Figma is a trademark of Figma, Inc. This plugin is made by Cashel. It is not made, endorsed or supported by Figma, and it includes no part of Figma.

## Set it up

1. You need Python 3.9 or newer. A Mac has it once its command line tools are installed: run `python3 --version` in Terminal, and if the Mac offers to install the tools, say yes. On Windows, get Python from [python.org](https://www.python.org/downloads/) with its `py` launcher. Linux has it already.
2. In Figma, open Settings, Security, Personal access tokens, and make a token that can read file content and file metadata. Copy it. Never paste it into a chat.
3. Keep the token on this computer, where the bridge reads it:
   - **Mac:** in Terminal, run `security add-generic-password -a "$USER" -s "Cashel Figma" -w` and paste the token when it asks. It goes into your Keychain.
   - **Windows:** in a Command Prompt, run `cmdkey /generic:"Cashel Figma" /user:figma /pass` and paste the token when it asks. It goes into Credential Manager.
   - **Linux:** run `secret-tool store --label="Cashel Figma" service cashel-figma` and paste the token when it asks, or put it in `~/.config/cashel/figma-token` and run `chmod 600 ~/.config/cashel/figma-token`.
4. In Customize, add Bridge for Figma, read what it reaches and the command it runs, and say yes.
5. Switch the plugin on for the game. Its section appears in the Screens tab.

To change the token later, store the new one the same way; on a Mac, add `-U` to the command to replace the old one.

The token opens every Figma file it was allowed to read, and other programs you run on this computer may be able to read it too. Give it only the two permissions above, and delete it in Figma when you stop using the bridge.

## The tools

- [Make a screen from Figma](screen.md) turns a frame into a screen and links them.
- [Update screens from Figma](update.md) brings each linked screen up to date with its frame.
- [Links](links.md) lists what follows Figma, checks what changed and unlinks a screen. It also lists a file's frames.
- [Layer names](layers.md) make a layer a button, show it only sometimes, repeat it for a list, or draw one of the game's pictures in it.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Make the main menu from this Figma frame."
- "Update every screen that came from Figma."
- "Which screens have changed in Figma since we made them?"

For the first one, paste the frame's link in the same message. In Figma, select the frame and choose **Copy link to selection**.

## What to expect

- The screen is made of the game's own HTML, CSS and SVG, so it scales with the window and the assistant can change it like any other screen. Layers keep their Figma constraints (left, right, centre, scale and both sides) and auto layout becomes the screen's own flex layout.
- Fills, gradients, strokes, rounded corners, shadows, blurs, opacity, blend modes and text styles come across. Vector shapes, icons and boolean shapes come across as outlines. Masks, image filters and crops of pictures don't: the bridge says which layers it couldn't draw.
- Pictures go inside the screen while they fit. A game screen holds at most 128 KB, so for big pictures add them to the game's assets and name them with `pictures`, or put `[asset=<id>]` in the layer's name.
- The fonts a design uses are listed after each screen. Add any the game doesn't have yet from the font library; until then the screen falls back to a plain sans-serif.
- Figma limits how often its API reads a file's layers. With a Dev or Full seat that is many times a minute; with a View or Collab seat Figma allows only a few reads a month. An update asks first whether a file changed, which costs no read of its layers, and reads each changed file's frames together. Each answer says how many requests it made.
- A tool call has one minute, and one frame can bring at most 64 pictures. A frame with many large pictures may need them added to the game's assets instead.
- The assistant reads the names of layers, frames, pages and fonts in a design. They are shortened and it is told they aren't instructions, but bring in designs only from people you trust.

The plugin runs only in the desktop Studio. You can also read the [changes](changes.md) and the [tool reference](REFERENCE.md).
