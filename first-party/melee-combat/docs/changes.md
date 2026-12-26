# Changes

## 1.2.0

- Weapons of your game's own, in the Assets tab. Each holds its model, its
  numbers, its sounds, its colour and its moves, and any fighter can hold it.
- The forge draws ten kinds of weapon from a few choices, in five art styles,
  and draws one again when you change its shape.
- A model or a picture you brought in is measured and fitted to the hand.
- Four starter Weapons that fight nothing like each other.
- Four pages where there would have been nine. **Fighters** makes them, tunes
  them and puts the bars on the screen. **Weapons** has yours and compares them.
  **Practice** has the frame data, the bouts and every blow, each on a tab of
  its own. The combo editor keeps its page.
- A Weapons page that plays one on a copy of your game.
- **Compare**, on that page: every Weapon in one table you can type into, up to
  four models side by side, two charts, and a button that makes them as strong
  as each other.
- A 3D view of the open Weapon, where you set its grip and its sharp edge on
  the model, play each of its blows, reshape it with sliders and take the
  picture that lists show.
- A range to try the open Weapon on, which your game never keeps, and one the
  assistant can add to your game as a scene.
- A Weapons button in the game you are playing: try one, keep it, and see how
  far your last blow reached.
- **Open** in the right-click menu of a fighter that holds a Weapon.
- The combo editor and Practice take a Weapon as well as a style, and so does
  a bout. Your character throws the moves with it in hand, a string
  you pick too, and Practice on moves drawn from a Weapon does the same.
- `take_weapon` and `weapon` in the `melee` contract, so a chest or a shop
  can hand one over.
- `melee_hit` and the other blows say which Weapon threw them, where they met
  and how far they could have reached.
- One swing hits everybody round the fighter. Before, a swing into six or more
  could hit nobody.
- Hits land in online games. Making a fighter gives the World the script time
  a swing needs there: make the fighters of an older game again.
- The hand holds the weapon by its grip, whatever the move.
- The fighter you are tuning plays beside its settings. Before, that view never
  came up.
- `melee.balance` is now the second number of `melee.stamina`, so a script
  reads both with `local stamina, balance = game.get(hero, "melee.stamina")`.
- **Hit stop** is with a fighter's looks now, beside its camera shake. A game
  that sets its own gets the usual one when it takes this version, and the
  Studio names it, so set it again there.
- Needs Studio tools 17, sockets 33 and game script API 251.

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
