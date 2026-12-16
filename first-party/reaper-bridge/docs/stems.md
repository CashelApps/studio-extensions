# Render stems in REAPER

The assistant can split a piece of music into stems, so a game can bring in drums, bass or strings as the action builds. Build the music with separate tracks in [Edit in REAPER](edit.md) and save it. Then ask the assistant for stems by the tracks' names. It makes a copy of the music in the game for each stem first, then this background tool renders each named track, soloed, into its copy.

- Every stem is rendered through the master mix of the whole project, so all the stems have the same length and line up. A track soloed in place keeps its sends, so reverb and other effects it sends to come with it.
- Track names are matched without regard to letter case. Each name must belong to exactly one track: rename tracks in REAPER if two share a name.
- The tool works on a copy of your saved project and never changes it. It needs the project to match the music in Studio, so save it in Edit in REAPER first.
- A stem from a muted track comes out silent, and the tool says so. Stems end where the project ends: add room at the end of the project for a reverb tail.

```cashel-call
{
  "tool": "render_stems",
  "arguments": { "asset": "battle_theme", "assets": ["battle_drums", "battle_strings"], "tracks": ["Drums", "Strings"] },
  "socket": "assistant.commands",
  "expect": { "says": "stems" }
}
```
