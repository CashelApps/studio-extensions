# Write a tree

Write a tree in the box on the left. A word comes first, then what it
takes, then the parts it holds in brackets, split by commas:

```
first(all(sees player 12, attack), patrol)
```

An outline works too: one word a line, with the parts it holds indented
under it. Press **Check** to read it without changing the game. The right
side draws the tree, each node marked by its kind (a branch, a wrapper, a
condition or an action), and the banner says what is wrong and how to fix it.
**Give it to** puts a tree that reads cleanly on an object.

Enter the exact object id under **Which object** on Make an enemy.
Keep a copy of the old tree before assigning a new one. The diagram
shows up to eight levels, and the preview spells out defaults. The
object keeps the entered text. A tree can have up to 1,200 characters,
120 nodes, 16 levels and eight memory slots.

Shares such as `chance 0.25` range from 0 to 1. Repetition counts are
whole numbers. For `keep_away 4 9`, put the nearer distance first.
Use `@health` for a component and `player` for a player. Check the
result in play because reading a tree cannot confirm that a character
actually has the components, animations or events it refers to.

Checking a ready-made brain's tree:

```cashel-call
{
  "tool": "check_tree",
  "arguments": {
    "from": "guard"
  },
  "expect": {
    "says": "reads cleanly",
    "changes": false
  }
}
```

A tree with a mistake is never given to an object:

```cashel-call
{
  "tool": "set_tree",
  "arguments": {
    "object": "goblin",
    "tree": "first(sees player"
  },
  "expect": {
    "stops": "nothing changed"
  }
}
```
