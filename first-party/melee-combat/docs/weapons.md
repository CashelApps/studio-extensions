# Weapons

A **Weapon** is something your game owns, like a model or a sound. It has a
model or a picture, says how it is held, how hard, fast and far it hits,
what it sounds like and which moves it is fought with. Each one is in the
**Assets** tab under Weapon, and any fighter can hold it.

## Make one

There are three ways to start:

- **Four to start with** draws an Iron Sword, a Hunter's Spear, a pair of
  Twin Fangs and a Stone Maul. They fight nothing like each other.
- **Forge one** draws a weapon you describe with a few choices: one of ten
  kinds, an art style, what it is made of and how long it is. Everything is
  drawn on your own computer, so no two games need the same sword.
- **Use a model of your own** measures a model you brought in, finds its
  handle, its tip and its sharp edge, and sets how big it should be. In a
  flat game it measures a picture instead.

The numbers follow the shape. A longer blade reaches further, a heavier one
hits harder and swings slower. Set a number yourself and it stays as you set
it, whatever you do to the shape afterwards.

## Shape it

Open a Weapon from the Assets tab. **Shape it** has its kind, its look, its
material, its sizes, its colours and its age. Press **Draw it** to draw it
again with what you changed. **Make another like it** keeps the first one and
draws a second.

The rest of the page is how it fights:

- **Edit its combos** opens its moves in the [Combo editor](combos.md). Moves
  you save there belong to the Weapon, so whoever holds it fights that way.
- **Fit it to the hand** measures its model again. **Take the other end** is
  for a weapon held by its tip, and **Turn it over** for one that leads with
  the wrong side.
- **Give it to the player** puts it in the player's hands from the start.
  **Carry it too** adds it beside what they hold, with a button that changes
  between them.

## Weigh them

The Weapons page puts them side by side: damage a blow, blows a second, how
far each reaches and what its best string takes. All of it is worked out for
somebody with 100 health, before the fighter's own Power counts.

**Watch it fight** plays the picked one on a copy of your game. Your game
stays as it is. [Frame data](frames.md) and [Try a bout](bout.md) take a
Weapon as well as a style.

## Hand one over while the game runs

A chest, a shop or a pick-up gives a fighter a Weapon with one line. See
[Using it from your own scripts](scripts.md).

## As the assistant makes one

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "make_weapon",
  "arguments": {
    "name": "Sunblade",
    "kind": "greatsword",
    "made_of": "crystal",
    "glow": "#ffcf6b"
  },
  "expect": { "changes": true, "says": "Made Sunblade, a greatsword" }
}
```
