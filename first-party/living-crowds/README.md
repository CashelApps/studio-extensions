# Living Crowds

Fill a game with people, in 3D or 2D. Draw a street, market, stand or parade on the
ground, and it fills with thousands who walk the pavements, wait at
crossings, stop at stalls, keep daily hours and make way for whoever comes
through. A crowd can cheer a goal, do the wave, gather round a busker or
run from a blast with no script. A town can have people of its own, each with
a home, a job, a name and a day to get through. Passers-by become real
characters up close, and cars keep the roads busy.

The plugin needs Studio tools 17, sockets 28 and game script API 246.

## What is in it

- `studio/crowds.json`: the popup, ten pages in a sidebar.
- `studio/place.json` and `studio/paint.json`: the stages people are drawn
  and painted on.
- `studio/*_view.json`: the live views the other pages show, one for each.
  All six run `show_crowds`, which changes only the copy a view plays.
- `studio/*.luau`: the tools the popup and the assistant both use, each with
  its input beside it.
- `studio/core/`: the plugin's rules, in plain Luau that knows nothing of
  Cashel: kinds of place and how many people fit (`kinds`), a day's hours
  (`days`), lines and places from what was drawn (`paths`, `plan`), busy and
  quiet ground (`paint`), stand-in people (`people`), reactions (`cues`),
  what is wrong with a crowd (`advice`), where a view looks and what is drawn
  over it (`view`), numbers in words (`say`), and a town's
  daily life (`town`), names (`names`) and who lives where (`settle`).
- `studio/cashel/`: what talks to the Studio. To carry the plugin to
  another engine, write it again for it. `game.luau` is all of it but for the
  drawing of a 2D game's stand-in people (`people_sheet`). A 2D game's
  places are turned into places on the ground there, so the rules in `core/`
  are the same for both.
- `game/`: what runs in the game: `cue` makes a crowd react, `passers` turns
  the nearest people into real characters, and `traffic` keeps cars on the
  roads.
- `skills/living-crowds/SKILL.md`: what the assistant reads to use it.
- `docs/`: a page for each page of the popup.
- `tests/`: the presses `cashel-studio plugin test` runs.

The engine moves and draws the people, from the `crowd` settings the tools
write on ordinary objects. A game that takes the plugin away keeps its
crowds.
