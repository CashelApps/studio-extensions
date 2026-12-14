# Behaviour trees

A Cashel plugin that gives enemies and other characters a brain: a
behaviour tree that sees, hears, remembers, chases, patrols, flees, hits
and shoots, in any 2D or 3D game.

- `game/trees.luau` is the one tree reader and runner. The game's tree
  brain (`game/ai.luau`) thinks with it, and the Studio tools read trees
  with the same file, so a tree the popup calls fine is the tree the game
  plays.
- `game/ai.json` and `game/shot.json` declare the tree brain and the
  shot it fires.
- `studio/` holds the four tools (`make_enemy`, `set_tree`, `check_tree`,
  `words`) and the popup (`trees.json`).
- `skills/behaviour-trees/SKILL.md` teaches the assistant to use it.
- `tests/` holds the plugin's own tests, which the Studio's Test plugin
  runs. See [Getting started](docs/index.md) to try a recipe in a game.

What a brain keeps between thinks lives in its `bt` state, which the
engine caps at 16 shared numbers and 2D vectors a behaviour: the target,
places it saw, heard and is heading for, timers, and four memory vectors
that hold up to 8 things a tree keeps in mind (`Trees.MOST_MEMORY`). A
script can keep nothing of its own between calls, so a written tree is
read again at each think; trees are short, and a brain thinks 5 times a
second on its own ticks.

Sight and shots use the engine's `cast_ray`, which meets nothing in a
flat game, so in 2D an enemy sees and shoots through walls. Every ray and nearby look
is guarded: a stage that has used all its rays leaves the brain seeing
nothing new that tick instead of stopping the script.

The tools take the plugin's game parts into the game with
`take_own_parts` where the Studio has it (Studio tools version 3).
In a Studio without it, take the parts from the Plugins list first.

The words follow the designs of Beehave and LimboAI (both MIT), with no
code taken from either; see `NOTICE-cashel.behaviour-trees.txt`.
