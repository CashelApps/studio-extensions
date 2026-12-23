# Other engines

Boss Fights runs in Cashel today. It is built so that a fight can be
carried to another engine without writing it again.
A copy for another engine is Cashel's to make or to agree to, as the licence
says.

- **The rules know no engine.** `game/rules.luau` decides who attacks,
  when a phase starts, where a warning lies and who is inside it. It is
  plain Lua: numbers and tables in, numbers and tables out. It runs as it
  is in Lua 5.1 to 5.5, LuaJIT and Luau, and can be read line by line into
  C# or C++.
- **The book is plain data.** `modules/encounters` is a table of names and
  numbers in metres and seconds. `read_fights` gives the same as JSON.
- **The rest is thin.** A fighter's body, the warning on the ground, the
  arena and the bar are what touches the engine, and each has a short
  recipe in the plugin's manifest saying what it does.

Two saved tests say when a copy is right, in the plugin's `portable`
folder:

- `answers.json` holds questions for the rules and what they answer.
- `scenes.json` holds nine short scenes, such as an attack stepped out of
  or an arena that shuts, with what has to happen and when.

A copy in any engine that passes both plays the same fight. The folder's
own README says how to run them.
