# Compare weapons

Every Weapon your game has, in one table: damage a blow, blows a second,
how far each reaches and throws, and what its best string takes. All of it is
worked out for somebody with 100 health, before the fighter's own Power
counts. Press a heading to sort by it, and press a row to open that Weapon.

## Change a number

Type over one. Say a blow should take 24, and the Weapon's Power is worked
out so that it does. Blows a second changes its Pace, and Reach and Throws
work the same way. Each change is one Undo.

## Side by side

Tick two or more to turn their models side by side at one scale, with what
differs marked. **Flat side** and **Edge on** turn them all at once, and
**Show their wires** draws the shape each is made of.

The charts under them show the ticked ones too: what each is good at, and
which are quick and which are heavy. Press a point to open that Weapon.

## Bring them level

**Even them out** gives the ticked ones, or all of them, the same damage a
second, damage a blow or best string. They meet at the middle one. Only how
hard they hit changes, so a dagger stays quick and a maul stays slow.

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "even_weapons",
  "arguments": { "weapons": ["Iron Sword", "Stone Maul"], "by": "per_second" },
  "expect": { "stops": "has no Weapon called Iron Sword" }
}
```
