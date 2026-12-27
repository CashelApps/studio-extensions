# Bring back from Audacity

Open a sound with [Edit in Audacity](edit.md), change it, then select **Bring back from Audacity** on the same sound in Assets. The tool asks Audacity for the mix of the project in front and puts it in the asset, where Undo reverses the change. You don't need the export window.

It needs Audacity 3 with its scripting on, as [the setup](index.md) describes.

- The tool takes the project whose window is in front. Audacity names a track after the file it was opened on, which has the sound's asset ID as its name. So the tool looks for a track with that name, such as `theme`, and stops if there is none. If you renamed that track or moved the work to another project, ask the assistant to bring back the project in front anyway. Its answer then names that project's tracks, so you can see it was the right one.
- It takes everything you would hear: muted tracks stay out, and a track on Solo plays alone. The mix starts at the project's start and is stereo if any track is.
- It comes back at the project's sample rate.
- If the mix reaches full scale the tool says so, since its loudest parts may be cut off. Turn it down in Audacity and bring it back again.
- Only what is selected changes in Audacity. Your project isn't saved or closed, so save it yourself to keep it.

```cashel-call
{
  "tool": "bring_from_audacity",
  "arguments": { "asset": "theme" },
  "socket": "tab.assets.item",
  "expect": { "says": "Brought" }
}
```
