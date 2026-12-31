# Update screens from Figma

Change the design in Figma, then press **Update all from Figma** in the Screens tab's Figma section, or ask the assistant. Every screen made from Figma is brought up to date with its frame in one change, which Undo takes back.

- `screens` names the screens to update; every linked screen when it is left out.
- The bridge first asks Figma whether each file changed since the screen was made, which doesn't read its layers. A file that hasn't changed costs nothing more, and the frames of a changed file are read together.
- A screen whose frame changed elsewhere in its file, but not itself, is left as it is and said to be the same as in Figma.
- A screen changed in the Studio since it came from Figma, by you or the assistant, is left as it is, so your change isn't lost. That covers a change made while the update was still asking Figma. Say `replace_my_changes` to write over it with the frame. To keep your changes and stop following Figma, [unlink](links.md) the screen.
- A screen taken out of the game, or whose frame was deleted in Figma, is skipped with a note saying so.
- What a button sends the game and when a layer shows come from layer names, so anybody who can edit the design can change them. When an update changes any, its answer lists what is new and what is gone, and past the first eight screens it names the rest. Instructions too long to show in full, and those past the first 64 layers that have any, are compared too, and the answer says when one changed.
- Each screen keeps the options it was made with (`fit`, `keep_background`, `pictures`).

```cashel-call
{
  "tool": "update_figma_screens",
  "arguments": {},
  "socket": "assistant.commands",
  "expect": { "says": "Figma" }
}
```
