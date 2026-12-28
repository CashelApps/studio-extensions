# Dialogue and Quest Kit

Quests and conversations for any Cashel game. Draw a quest with choices,
consequences and several endings, play it without starting the game, and
put it in. The kit writes the mission, what everyone says and the
player's progress, and gives players a talk box with choices, a quest
tracker, markers over people and places, banners and a journal in one of
seven looks. It also imports Yarn Spinner stories and shows what would
stop any conversation in the game working.

Requires Studio tools 3, sockets 12 and game script API 146 or later.
The kit reads Yarn Spinner's file format using its own Luau reader.
See `NOTICE-cashel.dialogue-quests.txt` for credit and licence terms.

## How it is put together

The kit is in two halves, so its quests can be carried to another engine.

- `studio/core/` knows nothing of Cashel: only text and tables go in and
  out.
  - `words.luau` reads and writes the lines quests are made of, such as
    `collect lamp 3: Find three lamps` and `standing.mara +5`.
  - `quest.luau` reads a whole quest, says what would leave a player
    stuck, and finds a way to each ending.
  - `play.luau` plays one: what the player can do now, and what happens
    when they do it.
  - `graph.luau` turns a quest into a drawing for the editor and back.
  - `quest.test.json` is two quests and the ways to play them, which every
    engine's runner must get right.
- `studio/cashel/` is the thin half that belongs to Cashel. `mission.luau`
  and `book.luau` write a quest as a mission and a Yarn Spinner story,
  `progress.luau` keeps a player's progress, `build.luau` puts it all in
  the game or takes it out, `place.luau` knows the game's people, items
  and places, `board.luau` and `desk.luau` keep the drawings and the
  popup, and `stories.luau` writes what everyone in a quest says.

A quest is kept as data in the first lines of its own story file, so a
game holds its quests even without the drawings, and `copy_quests` gives
them out as JSON.

## The rest of it

- `studio/popup.json` is the popup: Quests, Quest editor, Try it, Quick
  quest, Overview, Who talks, Import Yarn, Screens and How it works.
  `studio/quest.graph.json` is the editor.
- Each tool is a `.luau` file beside its `.json` input: `write_quest`,
  `try_quest`, `check_quest`, `build_quest`, `draw_quest`, `list_quests`,
  `remove_quest`, `copy_quests`, `make_quest`, `add_screens`,
  `story_map`, `import_yarn` and `give_talk`.
- `studio/screens.luau` writes the screens and holds the seven looks.
  `studio/show_play.luau` puts one on a copy of the game, with sample
  words where the game has none, and does the same for the quest being
  tried and a character's story. `look_stage.json`, `try_stage.json` and
  `talk_stage.json` are the popup's views of that copy.
- `game/quest.luau` is the Quest behaviour, which hands one quest to as
  many players at once as take it. `game/quest_talk.luau` is worn by
  whoever hands a quest out: it takes the player's yes in a conversation
  to that quest, and to the quest itself in games made with version 1.
- `skills/dialogue-quests/SKILL.md` is what the assistant reads.
- `tests/` holds the presses `cashel-studio plugin test` runs, and the
  examples in `docs/` run with them.

See [Getting started](docs/index.md).
