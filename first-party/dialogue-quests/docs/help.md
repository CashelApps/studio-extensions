# How it works

## What a quest can ask for

A task is a line, with a colon before what the player is told. Without
one, the kit writes it.

- `talk mara`: talk to someone.
- `reach dock within 4`: get to a place.
- `stay dock 10`: stay there for ten seconds.
- `collect lamp 3`: pick up items.
- `deliver lamp 3 to mara`: bring items to someone or somewhere.
- `defeat wolf`: beat someone.
- `defend gate 90`: keep something safe for ninety seconds.
- `survive 60`: stay alive.
- `ride boat`: get in a vehicle.
- `leave harbour beyond 30`: get away.
- `until coins.count >= 5`: wait for something to be so.

## What it can look at and change

- `standing.mara` is how someone feels about the player, from -100 to
  100. Everyone starts at 0.
- `facts.told_mara` is something that is so or isn't, by any name you
  choose.
- `pack.lamp` is an item in the player's pack.
- `coins.count`, or any other number or yes-or-no the player carries.
- `quest the_dark_lamp done` asks about another quest: `open`, `taken`,
  `done`, `failed`, or `ended told` for one of its endings.

A condition is `coins.count >= 5` or `facts.told_mara = no`. A change is
`coins.count +10`, `standing.mara -5` or `facts.told_mara`. A quest's
answers stay with the player, so a later quest can ask for them. That is
how a small choice comes back an hour later.

## In the game

A quest becomes one of the game's missions, a conversation, and progress
kept on the player, so it saves and plays online as the rest of the game
does. When several players take the same quest, each goes their own way
through it, unless **Everyone plays it together** is on. A line such as
"Mara likes that." shows when an answer changes how someone feels, and
the Start step can switch it off.

## Stories

A story is a set of nodes. Each node has a title, the lines characters
say (`Mara: The lamp went out.`), choices the player picks and commands
such as `<<jump Keeper_Talk>>`. A character talks by starting at a node,
which [Who talks](talk.md) sets.

## Another engine

The kit keeps quests as plain data. The rules that read, check and play
them know nothing of Cashel, and `copy_quests` gives a game's quests as
that data. A runner for another engine follows the same format, and the
quest part's recipe has a test that says what every runner must do.
