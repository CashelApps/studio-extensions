# Animation to sheet in Krita

Draw an animation on Krita's timeline, save it as a Krita file (`.kra`), and ask the assistant to turn it into a sprite sheet. The background tool reads the file, lays its frames out in rows and brings the sheet back into a picture of the game. The objects that already show that picture get its animation too, ready to play. It works on a copy and never changes your Krita file.

1. In Krita, set the animation's speed and its clip's start and end in the Animation Timeline docker's settings. The tool uses those frames.
2. Save the file on this computer, and give the assistant its full path.
3. Name the picture to fill. A background tool can change only assets that exist, so the assistant makes a picture first if there is none, for example a copy of another sprite, and an object that shows it.

- A drawing held for several frames is laid out once and stays on screen as long as it did in Krita. The timing comes from Krita's frames a second.
- `name` names the animation, such as `walk`. Without it, it takes the picture's asset ID. The new sheet and its animation take the place of the picture's old ones.
- `first` and `last` take other frames than the clip's. `scale`, from 0.05 to 1, draws them smaller. `columns` sets how many go in a row.
- A sheet holds up to 1,024 drawings and must fit the largest picture the game keeps. If it doesn't, the tool says so: choose fewer frames or a smaller scale.
- A file with no frames on its timeline, or with only empty ones, is refused. So is one with a file layer, which shows another file, or a vector layer, whose shapes and text Krita doesn't draw without its window: in a copy, turn that layer into a paint layer first. A vector selection, a filter or fill layer that uses another file, and a sound on another computer are refused too: in a copy, take them out.
- Reference pictures aren't part of the sheet.
- A file that holds more than 2 GB when unpacked is refused too.

```cashel-call
{
  "tool": "animation_to_sheet",
  "arguments": { "asset": "hero_walk", "file": "/Users/sam/Art/hero.kra", "name": "walk" },
  "socket": "assistant.commands",
  "expect": { "says": "drawings" }
}
```
