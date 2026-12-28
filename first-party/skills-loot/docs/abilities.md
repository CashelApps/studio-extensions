# Abilities

An ability is what heroes and foes do: a sword swing, a fireball, a heal, a
grapple, a turbo boost.

**How it works** is one of nine kinds:

| Kind | What it does |
| --- | --- |
| Shot | Fires something that flies: a fireball, an arrow, a rocket. |
| Area | Strikes a place in reach: a meteor, a trap, a rain of arrows. It can be seen coming down from above. |
| Around its user | Strikes everything round its user: a shockwave. |
| Cone | Strikes what is in front: a cleave, a breath of fire. |
| Chain | Strikes the nearest foe and jumps on to more: lightning. |
| On its user | Heals or strengthens its user and the friends near them. |
| Dash | Throws its user forward, striking what it passes. |
| Summon | Brings an object into play beside its user. |
| A script of your own | Shows where it lands, and [your script](scripts.md#an-ability-of-your-own) does the rest: watering a bed, casting a line, calling a horse. |

The form shows only what that kind uses. Above it a hero uses the ability
over and over on straw dummies, or on friends when it is one that helps, so
you see its reach, its ring and its colour as you change them. **As it
plays** works out what a hero of level 10 would do with it.

- **Damage or healing** is a number or a [formula](formulas.md), such as
  `12 + 1.8 * mind + weapon`. `weapon` is the damage of what they hold.
- **Costs** comes from a bar such as mana. **Ready again after** is its wait.
  **Winds up for** shows a warning on the ground before it lands, which
  gives a player time to step aside from a foe's.
- **Lasting effect it gives** burns, chills or strengthens whoever it
  reaches.
- **Reach** is how far off it may land. Aimed further, it lands at the end of
  its reach.
- **Push** throws back what it strikes. Below 0 it pulls.
- **Every hero knows it** needs no class or skill, such as a dodge.

Its rings, sparks and shots are drawn in its **Colour**. To use your own,
name your object under **What it fires or makes** or **What shows where it
strikes**.

What a **Summon** brings is one of your objects. Give it levels and abilities
too, with a class players can't pick, and it fights at its user's side and at
its user's level.

Critical hits, haste and life leech count for abilities. A plain hit made by
one of your own scripts has the damage and defence stats only.

## Lasting effects

A lasting effect is an object in your game with the effect behaviour, such
as one that burns for three seconds. Its entry here, of the same name, adds
what it gives while it lasts: +25% power, −30% speed. Not every effect needs
one.

An effect reaches whoever has the status behaviour. **Give it levels and
abilities** gives it to heroes and foes; a crate or a door with only health
is hurt, and never burns.

## The hotbar

A hero has 4 abilities ready at once. That can be 1 to 8, on the player's
abilities behaviour. Players move them about on the skills screen, or with
the number keys while pointing at one.
