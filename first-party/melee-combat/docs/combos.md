# Combo editor

A fighter's moves as a drawing. Each card is a move, and each wire is what
is pressed to go from one move to the next. **Start** holds the first moves.

1. Open a style, a fighter's own moves, or one of your game's
   [Weapons](weapons.md).
2. Add a card and pick its kind of blow. Numbers left empty are the
   blow's own, so change only what you want different.
3. Under **Follow-ups**, say what is pressed: `light`, `heavy` or `special`.
   A word before it says when: `hit heavy` only after the last blow landed,
   `parry light` after a parry, `back special` with back held. Of those
   that fit, the one that waits for the most is taken.
4. Join each follow-up to the move it leads to.
5. Press **Check and play**. Mistakes are marked on their cards. With none,
   [Practice](practice.md) opens and plays your moves against a partner.
6. Press **Give to the fighter**. Moves that came from a Weapon go back to
   it, for whoever holds it.

Every button of a fighter's pad is worth filling: a light and a heavy from
Start, something from a run, from the air, after a dodge and after a parry.

**Practise them** goes to Practice with the moves as they last read, and
**Back to the combo editor** there comes back. In Practice the character holds the
weapon of the style the moves came from.

**In words** holds the same moves as text, to copy into another game. See
[Moves in words](moves.md).

```cashel-call
{
  "tool": "check_moves",
  "arguments": { "moves": "start: light jab, heavy hook; jab: jab > light cross; cross: cross; hook: hook" },
  "expect": { "changes": false, "says": "3 moves" }
}
```

Opening a style in the editor, for the assistant to start from:

```cashel-call
{
  "tool": "load_moves",
  "arguments": {
    "style": "staff"
  },
  "expect": {
    "changes": false,
    "says": "Opened Staff: 11 moves"
  }
}
```

Moves are given to a fighter that is in the game already. Before that the
Studio says what to do first:

```cashel-call
{
  "start": [
    {
      "edit": "create_scene",
      "scene": "main",
      "name": "Main"
    },
    {
      "edit": "create_object",
      "object": "hero",
      "name": "Hero",
      "parent": {
        "scene": "main"
      }
    },
    {
      "edit": "set_setting",
      "target": {
        "on": "object",
        "object": "hero",
        "key": "player"
      },
      "value": 1
    }
  ],
  "tool": "save_moves",
  "arguments": {
    "fighter": "hero",
    "style": "hammer"
  },
  "expect": {
    "stops": "Make it one first with make_fighter"
  }
}
```

The practice uses the player, so a game with nobody to play has nothing to
show yet:

```cashel-call
{
  "tool": "practice",
  "arguments": {
    "style": "sword",
    "drill": "blocks"
  },
  "expect": {
    "stops": "no player yet"
  }
}
```
