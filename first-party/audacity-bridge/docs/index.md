# Bridge for Audacity

Use Audacity to work on a game's sounds and music in the desktop Studio. Open a sound in Audacity and export it to send it back, or let a tool trim, normalise, loop, vary or split music into stems for you. Each result comes back to the same asset as one change, which Undo in Studio takes back.

Audacity is a registered trademark of MuseCY SM Ltd. This plugin is made by Cashel. It is not made, endorsed or supported by Audacity's makers, and it does not include Audacity.

1. Get Audacity from [its download page](https://www.audacityteam.org/download/) and install it in its usual place. Audacity is free. Edit in Audacity works with Audacity 3 and 4. The other tools need Audacity 3, because Audacity 4 has no scripting: find it under [Audacity's releases](https://github.com/audacity/audacity/releases). You can keep both.
2. To use the other tools, open Audacity 3 and its Preferences, choose Modules, set **mod-script-pipe** to **Enabled**, choose OK and close Audacity. You do this once.
3. In Customize, add Bridge for Audacity and review what it reaches. If Studio cannot find Audacity, choose your installed program there. If you have two versions, choose Audacity 3 for the entry named Audacity 3.
4. Switch the plugin on for the game.
5. In Assets, select the sound or music you want to change.

## The tools

- [Edit in Audacity](edit.md) opens the sound in Audacity. Each time you export it over the same file, the asset updates.
- [Bring back from Audacity](bring-back.md) fetches the mix of the project you have open, with no export window.
- [Trim silence](trim.md) cuts the quiet start and end, or keeps the part between two times.
- [Normalise](normalise.md) sets the loudest peak, or how loud the sound is overall in LUFS.
- [Make a loop](loop.md) blends the end into the start, so the sound repeats without a click.
- [Make variations](variations.md) fills copies of a sound with higher, lower, faster, slower, louder and quieter versions.
- [Render stems](stems.md) renders chosen tracks of the project you have open into copies of the music that the assistant makes first.

Each update affects every use of that asset. Duplicate the asset first if you need a version alongside the original.

## Ask the assistant

With the plugin on, you can ask the assistant in the game's chat, in your own words. For example:

- "Trim the silence off the door sound."
- "Make the rain loop without a click."
- "Give me four variations of the footstep."
- "Bring back what I have open in Audacity."

## What to expect

- Trim, normalise, loop and variations start a copy of Audacity, work in it and close it again. Its window shows for a few seconds: leave it alone until it closes. **Close your own Audacity first.** The tools never share a copy that holds your work, so they stop and say so if one is open.
- Bring back and stems need your project open in Audacity. They only select, list and export there. Your sounds and your project's file stay as they are, and only what is selected changes.
- If Audacity shows a window of its own as it starts, such as a welcome or an update notice, the tool may wait for you to close it.
- With its scripting on, Audacity also takes commands from other programs on this computer while it is open. If you share the computer, other accounts on it may be able to send them too. To turn scripting off again, set **mod-script-pipe** back to **Disabled** in Audacity's Preferences, under Modules, and restart Audacity.
- A call has five minutes. If it runs longer it is stopped and nothing changes. Send at most 20 minutes of sound in one call.
- Sounds go to Audacity and come back as WAV files, at their own sample rate, in mono or stereo. The tools write the kind of WAV you last chose in Audacity's export window, 16-bit unless you changed it. Studio then keeps what comes back the way the game keeps that asset.

The editor and the plugin run only in the desktop Studio. Keep a backup of important Audacity projects. You can also read the [changes](changes.md) and [tool reference](REFERENCE.md).
