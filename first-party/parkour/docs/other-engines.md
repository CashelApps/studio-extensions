# Other engines

Parkour runs in Cashel today. Its rules are kept apart from Cashel, so they
can move to another engine without being written again.

## What is apart

| Part | What it is | Knows of Cashel |
| --- | --- | --- |
| `game/moves.luau` | Every rule and number of the moves | No |
| `game/poses.luau` | The pose of each move, for any skeleton | No |
| `portable/moves.json` | What the rules answer, step by step | No |
| `game/engine.luau` | Joins the rules to a character, its controls and the world | Yes |
| `game/show.luau` | Lays poses on bones, and draws the rope, dust and sparks | Yes |
| `studio/` | The pages and tools | Yes |

`moves.luau` calls no engine. It is plain Luau, with plain numbers in and
out, and three small tables:

- **A body**: where its feet are, its speed, its height and half its width,
  and whether it stands on the ground.
- **What the player wants**: which way they push, which keys are down, and
  how long ago they last asked to jump. Say `alone` for one that nobody
  plays: it climbs over what has stopped it without being asked.
- **A world** to ask: `ray` and `sweep` for what is solid, `line` for the
  nearest zipline or rail, `hook` for what a rope would hold, `place` for
  where a thing that moves is now, `slip` for how a floor slides, `waits` for
  what a player only goes over by jumping at it (leave it out for none),
  `rides` for whether something solid is a rail (leave it out if yours aren't),
  and `spare` for whether this step has time for one more look ahead: answer
  true, or share the looks out among a crowd as `engine.luau` does. A ray or a
  sweep that starts inside something answers with it at once, 0 away.

`Moves.step` answers with the speed to move the body at for this step, or
nothing when no move has it and it walks as it always does. Metres, seconds,
y up. The same numbers in give the same numbers out, so it suits a game that
rolls back online.

## Bringing it to another engine

1. Run `moves.luau` in a Luau runtime, or write it again in that engine's own
   language.
2. Replay `portable/moves.json`. Each case has the settings, the world as boxes
   and lines, the keys pressed at each step and where something else moves it,
   with the answers to expect.
   A new version is right when it gives the same ones. `studio/trace.luau`
   plays them here: `Trace.replay` takes a case and answers its path.
3. Write the engine's own layer: read the character and the controls, answer
   those questions about the world with its rays, and move the character
   at the speed the rules answer with.
4. Do the same for `poses.luau` if the engine lets you turn bones after its
   clips have played.
