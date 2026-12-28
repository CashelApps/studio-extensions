# Formulas

A box that takes a number often takes a formula too: a stat, an ability's
damage, a table's experience, what a level takes.

A formula is a sum with names in it:

```text
50 + 10 * vitality
12 + 1.8 * mind + weapon
min(75, 5 + 0.2 * agility)
100 * level ^ 1.5
```

- **Sums:** `+`, `-`, `*`, `/`, `%` for what is left over, `^` for a power,
  and brackets.
- **Helpers:** `min` and `max` of 2 to 8 numbers, `clamp(number, least, most)`,
  `floor`, `ceil`, `round`, `sqrt` and `abs`.
- **Names:** `level`, and any stat by its id, as its page shows it. An
  ability's damage may also use `weapon`, the damage of what is held.

A formula has at most 200 characters. When a name isn't known, or two stats
each wait for the other, the window says which one and nothing is saved.

What a formula works out is the stat before gear, skills and lasting effects.
Those add their points and then their percent.
