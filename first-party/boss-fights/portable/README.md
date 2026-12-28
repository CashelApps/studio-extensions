# Carrying Boss Fights to another engine

The plugin plays in Cashel. This folder holds what a copy for another
engine needs to prove that it plays the same fights. Everything here is
text, and nothing in it needs Cashel except `play.luau`. A copy is Cashel's
to make or to agree to, as the plugin's licence says.

| File | What it is |
| --- | --- |
| `../game/rules.luau` | The rules, in plain Lua. An engine that runs Lua takes the file as it is; for C# or C++ it is read across line by line. |
| `answers.json` | Questions for the rules, and what they answer. |
| `run.luau` | Asks a copy of the rules every question. |
| `scenes.json` | Nine short scenes and what has to happen in each. |
| `play.luau` | Plays a scene in Cashel. Write your own for your engine. |

## What to write

1. **The rules.** They take numbers and tables and give numbers and
   tables. They keep nothing between calls, read no clock and use no
   chance of their own: a seed goes in with the question. In an engine that
   runs Lua there is nothing to write.
2. **The thin layer.** Four parts touch the engine: a fighter, a mark (a
   warning on the ground with its strike, a shot or a trap), an arena and
   the boss bar. Each has a recipe in `cashel-plugin.json` that says what it
   does each tick. A fighter's tick is short: tell `Rules.think` what it
   sees, then do what the answer says.
3. **The book.** `read_fights` gives a game's book as JSON, in metres,
   seconds and degrees. Turn lengths into your engine's unit as you read it.

## Holding the rules to the answers

In any Lua from 5.1 on, from this folder:

```sh
lua run.luau
```

It prints how many of the answers were right, and names each that wasn't.
For a copy in another language, read `answers.json` in your own test:

- `book` is a book. Read it with your copy of `Rules.read` first.
- Each case names a function in `call`, gives it `give` in order, and
  lists what it gives back in `want`, in order.
- A few things are given by name: `{"fighter_of": "warden"}` is that
  fighter as `Rules.read` gave it, `{"attack_of": "warden", "attack": 2}` is
  its second attack, counted from 1, `{"fight_of": "gate"}` a fight,
  `{"waves_of": "gate"}` its waves, `{"whole_book": true}` the book,
  `{"player": {…}}` what `Rules.player` makes of it, and `{"none": true}` an
  empty table.
- With `steps`, one fighter starts fresh and is asked again and again. A
  step with `hurt` takes that much of its stance, any other thinks with `see`.
  What a thought gives back is written with the `mode` and `phase` it left the
  fighter in, `call` for whom it calls in and `calls` for how many, 0 for none.
- Numbers match to 1 part in a million. Only what `want`
  names is looked at.

## Playing the scenes

Each scene of `scenes.json` is played in a new, empty, flat level:

- `player` stands at `at`, with 100 health and a body 1 metre across.
- `fighters` stand where they are put. `is` is the fighter in the book, and
  `fight` the fight it belongs to.
- `arena`, if there is one, is made for that `fight`, with its middle at
  `at`.
- A place is `[across, along]` on the ground, in metres. Seen from the side
  there is no along, so add the two numbers up.

Then the `steps` follow one another:

| Step | What it means |
| --- | --- |
| `{"until": {…}, "within": 3}` | Wait for this event. It fails after 3 seconds without it. |
| … `"after": [0.9, 1.15]` | It has to come this many seconds after the last event waited for. |
| `{"never": {…}, "for": 2}` | It fails if this event comes in the next 2 seconds. |
| `{"check": {…}, "within": 1}` | Has to be true by then, or at once without `within`. |
| `{"hit": "warden", "points": 20}` | Takes health from one of them, as the player's own attack would. Leave a tenth of a second between two hits. |
| `{"move": "player", "to": [0, -5]}` | Puts the player there. |
| `{"wait": 0.5}` | Lets the game run. |
| `{"at_once": 1, "for": 10, "seen": ["left", "right"]}` | At most one of them warns or strikes at a time, and each of `seen` strikes. |

An event is named by `event`: `wake`, `warn`, `strike`, `phase`, `stagger`,
`start`, `wave`, `down` or `end`. Whatever else is written beside it, such as
`who` or `attack`, has to fit too.

A `check` can ask for:

- `player_health`: how much the player has, to half a point.
- `doing`: a fighter and what it does, such as `["warden", "staggered"]`.
- `standing`: how many of a fighter are up, such as `["husk", 2]`.
- `fight`: `waiting`, `fighting` or `won`.
- `gates`: `open` or `shut`.

When every answer and every scene is right, the copy is right.
