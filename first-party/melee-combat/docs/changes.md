# Changes

## 1.1.0

- Weapons of your game's own, in the Assets tab. Each holds its model, its
  numbers, its sounds, its colour and its moves, and any fighter can hold it.
- The forge draws ten kinds of weapon from a few choices, in five art styles,
  and draws one again when you change its shape.
- A model or a picture you brought in is measured and fitted to the hand.
- Four starter Weapons that fight nothing like each other.
- A Weapons page that plays one on a copy of your game.
- Compare weapons: every Weapon in one table you can type into, up to four
  models side by side, two charts, and a button that makes them as strong as
  each other.
- A 3D view of the open Weapon, where you set its grip and its sharp edge on
  the model, play each of its blows, reshape it with sliders and take the
  picture that lists show.
- A range to try the open Weapon on, which your game never keeps, and one the
  assistant can add to your game as a scene.
- A Weapons button in the game you are playing: try one, keep it, and see how
  far your last blow reached.
- **Open** in the right-click menu of a fighter that holds a Weapon.
- The combo editor, Frame data, Practice and Try a bout take a Weapon as well
  as a style.
- `take_weapon` and `weapon` in the `melee` contract, so a chest or a shop
  can hand one over.
- `melee_hit` and the other blows say which Weapon threw them, where they met
  and how far they could have reached.
- One swing hits everybody round the fighter. Before, a swing into six or more
  could hit nobody.
- Hits land in online games. Making a fighter gives the World the script time
  a swing needs there: make the fighters of an older game again.
- The hand holds the weapon by its grip, whatever the move.
- `melee.balance` is now the second number of `melee.stamina`, so a script
  reads both with `local stamina, balance = game.get(hero, "melee.stamina")`.
- Needs Studio tools 17, sockets 32 and game script API 251.

## 1.0.1

- Its parts can be copied into a game that already has a script of its own.
  Before, such a game refused them until something in it could fight.

## 1.0.0

- The first version: eleven fighting styles made from 24 kinds of blow, with
  combos, charged moves, blocks, parries, dodges, stamina, balance,
  knockdowns, hit stop and lock-on, in 3D, side-on and top-down games.
- Poses for any skeleton with no animations needed, a drawn weapon for each
  style, and swings, bursts, guards and a lock-on mark for every fighter.
- A popup with Make a fighter, Fighters, the Combo editor with its practice
  stage, Frame data, Try a bout, Every blow and Bars on screen.
- Health, stamina, rival and combo bars in five looks.
- The `melee` contract, for scripts and other plugins.
