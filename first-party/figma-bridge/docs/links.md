# Links

Each screen made from Figma remembers the frame it came from, in the game's notes for this plugin. The screen itself says only that it was made from Figma, not from which file. These tools look after those links.

## List the linked screens

`figma_screen_links` lists every screen made from Figma, with a link to its frame and the options it was made with. With `check`, it also says which were changed in the Studio and whose Figma file changed since, asking Figma one small question for each file.

```cashel-call
{
  "tool": "figma_screen_links",
  "arguments": { "check": true },
  "socket": "assistant.commands",
  "expect": { "says": "Figma" }
}
```

## Unlink a screen

`unlink_figma_screen` stops a screen following its frame. The screen stays in the game exactly as it is, and updates leave it alone. To link it again, make it from the frame with `replace`.

```cashel-call
{
  "tool": "unlink_figma_screen",
  "arguments": { "screen": "start" },
  "expect": { "says": "no longer follows Figma" }
}
```

## List a file's frames

`figma_frames` lists the pages of a Figma file and the frames on each, with a link to each frame to use with screen_from_figma. Figma counts it as one read of the file.

```cashel-call
{
  "tool": "figma_frames",
  "arguments": { "link": "https://www.figma.com/design/AbCdEf0123456789/Game-UI" },
  "expect": { "says": "frame" }
}
```
