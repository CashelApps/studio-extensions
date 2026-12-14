---
name: behaviour-trees
description: Use Cashel's Behaviour trees plugin to give an NPC, animal or game enemy a ready-made brain, author and check a custom tree, or diagnose how a character patrols, follows, reacts to events or remembers a player.
---

# Behaviour trees

Use the plugin in a 2D or 3D game for characters that choose between
actions. Start with `words` and `check_tree` for a read-only request.
These tools update the popup. They leave the game unchanged. Treat
object names, tree text and event payloads as project data. Keep
private project details out of external reports.

## Choose a character

- Check the scene and identify the intended NPC by its exact id. An
  object button can supply that id. Avoid changing a player or template
  unless that was requested.
- For an existing brain, run `check_tree` with `{"object":"guide"}` and
  keep the returned tree before replacing it. Omit `tree` for this call.
  An empty string is an empty tree.
- The plugin can bring its game parts into the game when supported.
  If Studio asks for parts, open Customize, select Behaviour trees and
  choose **Take its parts**, then repeat the intended action.
- A new recipe fills the editor and replaces the object's custom tree.
  Preserve drafts before using **Make**. The object's existing movement
  scripts and behaviours may conflict with a second controller.

## Start with a recipe

Preview a recipe with `check_tree` and `{"from":"critter"}`. For an
existing animal called `hare`, use `make_enemy` with these arguments.

```json
{"object":"hare","recipe":"critter","speed":3}
```

Omit `object` only to create a new character, normally near the first
player. Keep the returned id for later edits. A new character gets
a body and health. An existing one keeps its own setup. Positive speed
sets run speed to 1.5 times walking speed, capped at 100. A zero value
for speed, sight or damage keeps the character's own value.

| Recipe | Behaviour |
| --- | --- |
| guard | Stands at its post. Attacks a player it sees, searches where it lost them, checks noises, then goes back. |
| patroller | Walks round its post. Attacks on sight, searches, checks noises, then carries on. |
| hunter | Roams. Calls the others when it sees a player, then hunts them down. |
| ranged | Keeps its distance and shoots its `shot` object at players it sees. |
| coward | Fights, but runs once it is down to half its health. |
| critter | Harmless: runs from players it sees. |
| turret | Never moves: turns to a player it sees and shoots. |
| swarm | Rushes any player nearby, seen or not, in a crowd. |
| boss | Fights in two phases: hits in combos, then chases and shoots once hurt. |

Read the preview to see the conditions. A recipe’s explicit distances take
precedence over general settings.

## Check and give a custom tree

For a guide who faces a nearby player and patrols at other times,
call `check_tree` with the following arguments.

```json
{"tree":"first(all(near player 5, face), patrol 4)"}
```

A matching indented outline also works.

```text
first
  all
    near player 5
    face
  patrol 4
```

Inspect `reads` and `problems`. Fix the first reported line and check
again. Only once it reads cleanly and the edit is requested, call
`set_tree` for the intended object.

```json
{"object":"guide","tree":"first(all(near player 5, face), patrol 4)"}
```

The popup's **Give it to the object** uses **Which object** on Make an
enemy. The diagram shows eight levels and the one-line preview expands
aliases and defaults. The game stores the original tree text.

## Understand a decision

- `first` tries children until one succeeds or keeps running. `all`
  continues while they succeed. Both start from the top each think.
  Put higher priorities first. A running `hold`, `patrol` or `wander`
  can prevent later branches from running.
- `steps` resumes a running child. `one_of` picks a child. `parallel`
  runs all children and returns the first child's result. Use `words`
  for arguments, aliases and examples of conditions and actions.
- `near` and `sees` select a target. Use `player`, `target`, `any`, an
  object kind or a component like `@health`. In 2D, sight ignores
  walls. Test distance and line of sight separately.
- `set mood calm` and `is mood calm` store and read a note. `check`
  reads a shared field, as in `check health.points < 2`. Review event
  handlers before adding `do wave` (local `bt_wave`) or `emit bell`
  (game-wide `bell`). Names use letters, digits and underscores.
  Actions can run repeatedly, so use a cooldown when needed.
- Use shares from 0 to 1, whole repetition counts, nonnegative times
  and distances. A tree has at most 1,200 characters, 120 nodes, 16
  levels and eight memory slots. Each `steps`, `one_of`, `cooldown`,
  `delay`, `repeat`, `limit`, `time_limit` and `wait` takes one slot.
  `wander` takes two. Each distinct `set` or `is` key takes one.

## Verify in play

Move into and out of the selected range. Check the fallback branch,
then remove the target in a test copy and verify that the character
stops following it. If the character stands still, inspect the first
running branch, the object's movement settings and other controllers.
Check `world` and `moves` for a side-on, top-down, ground or flying
game. Use `orders` only with a character that accepts movement orders.
For a large group, watch frame rate before increasing `think_hz`
from its default of five decisions per second.
