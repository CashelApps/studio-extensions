# Render stems in Audacity

The assistant can split a piece of music into stems, so a game can bring in drums, bass or strings as the action builds. Open the music's project in Audacity, with a named track for each part. Then ask the assistant for stems by the tracks' names. A tool can change only sounds that already exist, so the assistant first makes a copy of the music in the game for each stem, then this tool renders each track into its copy.

It needs Audacity 3 with its scripting on, as [the setup](index.md) describes, and takes the project whose window is in front.

- Every stem starts at the project's start and is as long as the whole project, with silence where its track has none, so the stems stay together when they loop.
- Each stem has its own track's volume, pan and effects, and then the project's master effects.
- Track names are matched without regard to letter case. Each name must belong to exactly one track: rename tracks in Audacity if two share a name.
- Turn off Solo and Mute on the tracks you want first. The tool stops and says so if a track is on Solo, or one you named is muted.
- Your project stays as it is, apart from what is selected.

```cashel-call
{
  "tool": "render_stems",
  "arguments": { "assets": ["battle_drums", "battle_strings"], "tracks": ["Drums", "Strings"] },
  "socket": "assistant.commands",
  "expect": { "says": "stems" }
}
```
