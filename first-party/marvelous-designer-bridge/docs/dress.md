# Dress in Marvelous Designer

Choose **Dress in Marvelous Designer** on a character in Assets or **Dress character in Marvelous Designer** on an object. Marvelous Designer opens with the bridge's script.

1. Press **Run** in the Python Editor before you make anything. The character comes in as the avatar, in its rest pose, at its real size. If the window already has clothes in it, the script stops and changes nothing. Save them if you want them, start a new project, then press Run again. It can't tell about other unsaved work, such as a posed avatar or props with no clothes, and starting replaces it, so save that first.
2. Make or drape the clothes. Leave the avatar where it is and don't change its shape: the bridge refuses clothes made on a moved or changed body.
3. Press **Run** again. The bridge exports the clothes, fits each point to the nearest place on the body and gives it that place's bone weights. Studio brings back the character wearing them as one change you can undo. Check in Studio that they arrived: Marvelous Designer can't tell when Studio refuses a send.

Press **Run** again whenever you change the clothes. Each send replaces the clothes from the last send, so the character never wears two copies. Close Marvelous Designer to end the session, and close it before Studio. A send made after Studio has closed doesn't reach the game.

The next session reopens the saved project while its Studio version matches. If the character changed in Studio, or Studio refused your last send, a fresh project starts and the older one is kept beside it with `-previous-` in the filename.

## Your earlier clothes projects

Undo in Studio brings back the character, not the Marvelous Designer project. So the first send of a session keeps a copy of the project that session opened, with `-previous-` in the filename. To go back to it, open that copy in Marvelous Designer. If another window sent clothes for the same character meanwhile, its project is kept the same way. The copies are in the game's work folder beside the project, and you can delete the ones you don't need.

Each send saves your clothes before the long part. If Marvelous Designer closes before they reach Studio, they stay in the same folder with `-unsent-` in the filename, and the next session tells you.

The clothes move with the character's bones in the game, like a tight costume. They don't swing on their own. Check them in the game's moves, especially at the shoulders and hips, and drape again with looser patterns if they stretch.

## Avoid overwriting newer edits

Dress one character in one window at a time. Avoid changing the character in Studio while Marvelous Designer has it open. If Studio changed the character, close the session and start again from Studio.

```cashel-call
{
  "tool": "dress_in_marvelous",
  "arguments": { "asset": "hero" },
  "socket": "tab.assets.item",
  "expect": { "says": "Opened" }
}
```
