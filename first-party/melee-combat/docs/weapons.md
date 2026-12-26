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

A grip, a direction or a sharp edge you moved by hand stays moved when the
forge draws the same kind of weapon again. A model or a picture you brought in,
or changed since the forge drew it, is never drawn over: the forge draws a new
one beside it, once you press **Draw it**.

## See it in the hand

**In the hand** is a 3D view of the open Weapon with its own tools round it.

- **Set the grip**, **Set where it points** and **Set its sharp edge** take
  a click on the model. Drag a mark to move it. **Fit it for me** measures all
  three, and **Turn its edge** has the next side lead.
- **Swing it** plays a blow on the model, the way a fighter throws it, with
  the line its tip flies along and what it does as it lands. Pick the light,
  heavy or special one, or the best string of them, and slow it down to look.
- The numbers along the top belong to that blow: its damage, its reach, when
  it lands and how long it takes from start to end.
- For a weapon the forge drew, the sliders on the right change its length,
  curve, wear and colours. Each one is drawn as you let go.
- **More** has **Use this view as its picture**. Turn the model how you like it
  first. Lists show that picture from then on, and the forge leaves it alone
  when you reshape the Weapon.

## Try it on a range

**Try it** puts the Weapon in your own character's hands, on a small range
with a target and a crate. Press Play and use your game's own buttons. The
target can stand still, block, swing, parry, dodge or fight back. This range is
never part of your game, but its sliders do change the Weapon, so you can
tune its power, pace, reach and knock back between swings. When the assistant
sets up a range for you, it adds one to your game as a scene called Weapon
range, which you can delete once you are done.

## Try one in the game you are playing

While you play, **Weapons** beside Stop lists what your game has. Ctrl+Shift+E
opens it too, or Cmd+Shift+E on a Mac. **Try it** puts one in your hands there
and then. The game you saved still starts as it did, until you press **Keep it
from the start**.

After a blow you see how far it could have reached, where it met them and
what it took, or that they blocked, parried or dodged it. Right-click a
fighter in the game window and pick **Open Iron Sword**, or whatever they
hold, to change it.

Where several people play on one computer, the first of them who can fight
takes it up.

## How it fights

The rest of the page has:

- **Edit its combos** opens its moves in the [Combo editor](combos.md). Moves
  you save there belong to the Weapon, so whoever holds it fights that way.
- **Fit it to the hand** measures its model again. **Take the other end** is
  for a weapon held by its tip, and **Turn it over** for one that leads with
  the wrong side.
- **Give it to the player** puts it in the player's hands from the start.
  **Carry it too** adds it beside what they hold, with a button that changes
  between them.

Under **Your weapons**, **Open it** goes to a Weapon's 3D view, its shape and
its numbers. **Watch it** plays it on a copy of your game, which stays as it is.
[Practice](practice.md) takes a Weapon as well as a style, for its moves and
for a bout.

## Compare

Every Weapon your game has, in one table: damage a blow, blows a second,
how far each reaches and throws, and what its best string takes. All of it is
worked out for somebody with 100 health, before the fighter's own Power
counts. Press a heading to sort by it, and press a row to open that Weapon.

### Change a number

Type over one. Say a blow should take 24, and the Weapon's Power is worked
out so that it does. Blows a second changes its Pace, and Reach and Throws
work the same way. Each change is one Undo.

### Side by side

Tick two or more to turn their models side by side at one scale, with what
differs marked. **Flat side** and **Edge on** turn them all at once, and
**Show their wires** draws the shape each is made of.

The charts under them show the ticked ones too: what each is good at, and
which are quick and which are heavy. Press a point to open that Weapon.

### Bring them level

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

Four to start with come from one call, each with a model, a picture and
moves of its own:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "starter_weapons",
  "arguments": { "look": "toon" },
  "expect": { "changes": true, "says": "Hunter's Spear" }
}
```

The rest work on Weapons the game has, by their names or their ids.
`list_weapons` says which those are:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "list_weapons",
  "arguments": {},
  "expect": { "changes": false, "says": "The game has no Weapon yet" }
}
```

Where a game has no Weapon of that name, each says so and changes nothing.
To set the numbers a Weapon comes to:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "set_weapon",
  "arguments": { "weapon": "Iron Sword", "damage": 14, "swings": 1.6, "reach": 2.1 },
  "expect": { "stops": "has no Weapon called Iron Sword" }
}
```

To hand one to a fighter, beside what it holds already, and to change what
the player holds in the game that is running:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "give_weapon",
  "arguments": { "weapon": "Hunter's Spear", "fighter": "hero", "beside": true },
  "expect": { "stops": "has no Weapon called Hunter's Spear" }
}
```

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "try_weapon",
  "arguments": { "weapon": "Twin Fangs" },
  "expect": { "stops": "Make the player a fighter with make_fighter first" }
}
```

To fit a model you brought in to the hand, and to turn a blade whose edge
faces the wrong way:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "fit_weapon",
  "arguments": { "model": "old-axe", "name": "Found Axe", "style": "axe" },
  "expect": { "stops": "Bring it in from the Assets tab first" }
}
```

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "turn_weapon",
  "arguments": { "weapon": "Found Axe", "by": 180 },
  "expect": { "stops": "has no Weapon called Found Axe" }
}
```

And to open one, play its blow in its 3D view, or swing it at a target:

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "open_weapon",
  "arguments": { "weapon": "Iron Sword" },
  "expect": { "stops": "has no Weapon called Iron Sword" }
}
```

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "show_swing",
  "arguments": { "weapon": "Iron Sword", "blow": "Heavy", "slow": true },
  "expect": { "stops": "has no Weapon called Iron Sword" }
}
```

```cashel-call
{
  "space": "3d",
  "start": [
    { "edit": "create_scene", "scene": "main", "name": "Main" }
  ],
  "tool": "weapon_range",
  "arguments": { "weapon": "Iron Sword", "drill": "parries" },
  "expect": { "stops": "has no Weapon called Iron Sword" }
}
```
