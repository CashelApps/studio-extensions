# Dialogue and Quest Kit

Conversations and quests for any Cashel game. Paste a Yarn Spinner
story and the kit makes it one of the game's dialogue files, fixing what
Cashel reads differently and saying what it changed. Describe a quest in a
few lines and a character hands it out in conversation, tracks the
player's progress and thanks them at the end. The Overview shows every
story, who talks, every quest and anything that would stop them working,
and Screens adds a talk box, its choices and a quest tracker in one of five
looks that the game's own style can restyle.

Requires Studio tools 3, sockets 7 and game script API 145 or later.
The kit reads Yarn Spinner's file format using its own Luau reader.
See `NOTICE-cashel.dialogue-quests.txt` for credit and licence terms.

## What is in it

- `studio/popup.json`: the kit's popup, with its Overview, Who talks,
  Quests, Import Yarn, Screens and How it works pages in a sidebar. The
  Overview's To fix count shows beside its name.
- `studio/story_map.luau`: the Overview's map, which changes nothing.
- `studio/import_yarn.luau` and `studio/yarn.luau`: the Yarn import. It
  reads Yarn 1, 2 and 3 and the Yarn editor's JSON, renames titles Cashel
  can't read and the jumps to them, declares the variables a story uses
  that the player doesn't carry, and names the commands it runs.
- `studio/make_quest.luau`: the quest maker. Steps are lines such as
  `talk keeper`, `reach dock within 4`, `collect shell 3`,
  `deliver shell to chest`, `defeat crab`, `defend gate 30` or
  `survive 60`, each with an optional `: what the player is told`.
  Rewards are lines such as `coins.count +25`. Then chains a quest on to
  the one that follows it.
- `studio/give_talk.luau`: Make them talk, on the Who talks page and on
  a character's row in the Objects tab too.
- `studio/add_screens.luau`: the talk and quest screens, as one marked
  block in the HUD whose `--dq-` variables set its colours, corners and
  font.
- `studio/talk.luau`, `studio/game.luau`, `studio/util.luau` and
  `studio/json.luau`: what the tools share.
- `game/quest_talk.json` and `game/quest_talk.luau`: the Quest talk
  behaviour, which hands a quest to the player whose conversation runs
  `<<quest_start>>`. The quest maker brings it into the game.
- `skills/dialogue-quests/SKILL.md`: what the assistant reads to use it.
- `tests/`: the presses `cashel-studio plugin test` runs.

See [Getting started](docs/index.md) for examples. Play a quest from
the initial offer through to completion and check its reward once.
