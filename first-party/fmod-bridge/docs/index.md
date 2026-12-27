# Bring an FMOD Studio event into your game

Use your own licensed copy of FMOD Studio and recordings you have the right to use. The plugin reads event settings from your open project through the [FMOD Studio scripting terminal](https://www.fmod.com/docs/2.03/studio/scripting-terminal-reference.html). Game playback uses your game's own sound or music assets. No banks or editor software go into the game.

## Set up

1. In **FMOD Studio 2.03**, enable **Script Server** in Preferences under Interface. Use port **3663**, restart FMOD Studio and open a copy of your project. While Script Server is on, any program that can reach that port can run code in FMOD Studio with your project open. A web page open in your browser may be able to send to it too, so close pages you don't trust. Keep it to this computer and turn it off when you finish. Select one event in the Events browser.
2. In desktop Studio, enable **Bridge for FMOD Studio** for the game. Review its permissions and [Python 3.10 or newer](https://www.python.org/downloads/) in Customize. Choose your installed Python executable there if needed.
3. Add every WAV the event uses to your game first. For a simple import, match each asset ID to its WAV filename without the extension, including capitals. Use distinct filenames. Studio gives the plugin a local WAV copy of the selected asset. The plugin leaves the WAVs in both projects alone.

## Bring it in

In Assets, choose a sound used by the event and press **Import FMOD Studio event**. This is the main sound. Its ID can be up to 60 characters long. For a sound called `step_left`, play `cue_step_left` in the game. Repeating the import on the same sound refreshes that event: it replaces changes you made to the event in Studio, and one Undo brings them back. For another event, use a different main sound. Check Studio's report and play the game to verify the result.

The assistant can read the selected event without changing either project by calling `import_fmod_event` with `{"asset":"step_left","inspect":true}`. The report gives the event path, level of the event's master track, layer count and a list of parameter and source names.

To supply an exact path, map a different filename or connect a parameter, use this example with `import_fmod_event` or `watch_fmod_event`.

```json
{
  "asset": "step_left",
  "event": "event:/Player/Step",
  "sounds": {
    "Right Step": "step_right"
  },
  "parameters": {
    "Drive": "player.drive"
  }
}
```

Here `Right Step.wav` plays the game's `step_right` sound. `Drive` follows a shared field of the object playing the event. `Speed` follows the object's speed by default. Map each other parameter to `speed` or an existing shared `component.field`. You can replace `asset` with `assets` to send up to 16 IDs, main sound first.

## Follow changes

**Watch FMOD Studio event** reads the event now and checks for changes about every three seconds for up to eight hours. Unsaved changes count. It stays with the same event even if you select another one. Keep both projects open. Switching to a different project file ends the watch, even for a copy of the same project. Delete `WATCHING.txt` from the sound's local work folder to stop. A new watch or successful one-time import for the same sound also ends that watch. If Studio stops unexpectedly the watch ends too, which can take about an hour and a half on Windows. If the connection fails, the target changes or an unsupported edit stops the watch, read `Status.txt` in the work folder, check the event and its mappings, then start again.

Studio Undo reverses one accepted update to the game. Stop watching before undoing edits. The editor has its own save and undo commands.

## Change the level in FMOD Studio

Only request this when you want to change **the event's master track** in the open project. Ask the assistant to use `import_fmod_event` with the exact event path and an absolute level between −80 and 0 dB, for example `{"asset":"step_left","event":"event:/Player/Step","level_db":-6}`. Add any needed sound and parameter mappings.

The first call prepares `REVIEW.txt` in the sound's work folder. It names the open project, the event, what changes and the old and new levels, followed by the sound and parameter mappings. Check all of them. To approve this one change, rename the file yourself to `APPROVED.txt` and retry the same request within 15 minutes. The bridge can't tell who renamed the file, so keep other programs and assistants that can change your files away from it. To decline, delete it or leave it alone. A request for a different change won't replace a proposal you may still be reading: for an hour it is refused until you delete `REVIEW.txt`. An approval is used once. Switching project files or changing the target, level, assets or mappings requires a new proposal and approval. The editor stays unsaved. Verify the result before saving, especially if Studio could not finish importing it. Studio Undo cannot reverse this external edit.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "What is in the event I have selected in FMOD Studio?"
- "Bring in the FMOD event for the left step, and use the right step sound for `Right Step.wav`."
- "Follow this FMOD event while I work on it."

## Supported events

- Use timeline tracks with single instruments or multi instruments containing WAVs. An instrument becomes one layer. The bridge reads playlist choice, weight, start delay, level and pitch. Keep each start within two seconds of the start of the event.
- Numeric parameter conditions can select a layer. Use simple track volume or pitch curves driven by a game parameter. Avoid timeline automation.
- For music, place one tempo marker and optional named destination markers on the timeline. Use a quarter-note beat. Match the starting point of the music and the game WAVs.
- Use a separate, simplified event for nested events, programmer instruments, scatterers, transitions and complex modulation. Fades, effects, spatial routing and loop regions stay in FMOD Studio.

Use up to eight layers, 32 sounds per layer, eight parameters, 16 points per curve and 64 distinct music markers. Use 20 to 400 beats per minute and 1 to 16 beats per bar. Curves are straight between imported points. The game can sound different where the editor uses other interpolation or mixing. Check both by ear.

See [changes](changes.md) and the [tool reference](REFERENCE.md).

## Try both tools

The asset button supplies the selected ID. Use the assistant for optional settings. When calling the assistant tool, also supply the open game's ID as `game`. An assistant watch lasts only for its active game request. Start the watch from Assets for a longer session.

```cashel-call
{
  "tool": "watch_fmod_event",
  "arguments": {
    "asset": "step_left"
  },
  "socket": "tab.assets.item",
  "expect": {
    "says": "Started"
  }
}
```

```cashel-call
{
  "tool": "import_fmod_event",
  "arguments": {
    "asset": "step_left"
  },
  "socket": "tab.assets.item",
  "expect": {
    "says": "layers"
  }
}
```
