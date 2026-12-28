# Changes

## 1.1.0

- Its pages show real fighters. A page used to describe a fight with a
  drawing. It now plays one on a copy of your game, with your own character.
  The fight starts as the page opens and is seen from the side, so neither
  fighter hides the other. The view goes along with both of them and backs
  away when they part.
- **Fighters** plays the fighter you are tuning, so a change to its power,
  reach or dodge is seen as you make it.
- **Practice and frame data** lists every string a move set has, with its
  buttons and its damage. Press one and your character throws it over and
  over beside it, at a partner who stands, blocks, parries, dodges, swings or
  fights back. Every move has a **Watch** button too.
- **Check and play** in the **Combo editor** opens Practice on your moves once
  nothing is wrong with them.
- **Try a bout** shows the two sides fighting in your game, beside the
  result of the ten bouts.
- **Every blow** throws the blow you pick, and says which styles use it.
- **Bars on screen** plays a fight on the player's own screen, with the bars
  on it.
- A style's speed, reach and power are bars with their numbers.
- Fixed: **Tune**, **Frame data** and **Make a fighter** on the Fighters
  page went to a style and not to the fighter or page they name.
- Fixed: partners and rivals made by the plugin now show their colour on 3D
  characters, blue for a partner and red for a rival.
- **Fights only** is a new setting of the Melee fighter behaviour. It names
  the one object a fighter goes for, for a duel or a hunter.
- Fixed: a practice partner or one side of a bout could turn on the player.
- Fixed: a practice pair or a bout left to run pushed itself across the map
  and out of view. They now walk back to where they began between rounds, with
  **home**, a new step for a fighter that plays by itself.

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
