# Help

## No words show on the screens

The game has no font. Pressing **Write the screens again** on
[Screens](screens.md) adds the look's own fonts.

## A key does nothing

- The hero needs abilities. Give them on [Overview](overview.md), and put one
  on the hotbar from the skills screen.
- Another part of the game may use the same key. The hotbar's keys are the
  controls `skill_1` to `skill_8` in the game's settings.
- A slot that is grey is still waiting, and one with a dim picture needs more
  mana than there is.

## Foes don't fight back

A foe needs a class with an ability in it, and someone from another side in
sight. If your game uses teams, check that the foe and the player are on
different ones. Its abilities behaviour also has **by itself**, which must be
on, and how far it **sees**.

## A foe gives no loot

- It needs a loot table: see [Loot tables](loot.md). Its **Weight of nothing**
  may be high.
- It must be beaten by losing its health. A script that takes a foe out of
  the game without that skips its loot. Have the script deal damage, or call
  `Rpg.drop` first.

## A skill can't be learnt

Its card on the skills screen says why: points, a level, a skill before it,
or points in the tree.

## My numbers changed and the game didn't

Press **Save** on the page. Heroes with a saved game work their stats out
again from the new book when they next play. The points spent on a skill or a
stat you took out come back to spend again, and a hero whose class is gone may
pick another.

## Something I changed by hand is gone

Undo takes back any press of this window. Screens you changed by hand are only
written over when you ask for it. An update to the plugin never touches your
book, your items, your screens or your saved heroes.

## Taking it out

Switching the plugin off leaves the game playing as it is, with every part it
uses. To take it out of a game, delete the levels, abilities and treasure
behaviours from your objects, then its screens and the `rpg_book` module.
