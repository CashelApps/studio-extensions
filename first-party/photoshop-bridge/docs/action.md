# Play an action

Photoshop's actions are recorded steps you can play again, such as a colour grade, a sharpen for small sizes or an outline. Ask the assistant to play one of yours on a picture or a set of pictures, naming the **action** and its **set** as Photoshop's Actions panel shows them. With no set, it looks in **Default Actions**. Photoshop plays it in the background on its own copy of each picture, and Studio brings every result back as one change you can undo.

- An action that asks questions plays with Photoshop's dialogs off, so it uses the values it was recorded with. A Stop or message step still waits for an answer in Photoshop, and the job runs out of time if nobody gives one, so pick actions without them.
- An action that opens other documents, such as a duplicate, has them closed afterwards: only the picture Studio sent comes back.
- If the action fails or closes the picture on any picture, nothing comes back, and the assistant passes on what went wrong.
- An action that saves files elsewhere still does so: Studio cannot stop it. Pick actions that only change the picture.
- An action can also step to another picture you have open. So the tool stops before it plays anything if one of them has changes that aren't saved, and says which. If the action then changes one, the tool stops there, names it and brings nothing back: undo that change in Photoshop before you save. It can't notice a change the action saved by itself.
- Studio stops waiting after five minutes, but Photoshop may carry on with the action it is playing. Nothing from it comes back to the game.

Every result comes back as an 8-bit RGB PNG, so an action that turns a picture grey or indexed comes back in full colour.

```cashel-call
{
  "tool": "run_action",
  "arguments": { "asset": "hero", "action": "Vignette (selection)" },
  "expect": { "says": "played" }
}
```
