# Levels

A level is a scene of your game with a battle of its own. The first battle
you set up is the first level. This page lists them all in the order they
are played, shows the one you pick on its own ground, and says how hard each
is before anyone has played it.

## Its levels

[Add a level](add_level.md) copies one you have, ground and all, and gives
it a battle of its own. Pick a level in the list to see it, name it, move it
earlier or later, or take it out.

Every other page works on the level you pick here, and has a list of levels
at the top to change it.

## How hard each one is

Say how often the first level should be won and how often the last, out of
100 battles, and how it goes between them: harder by the same each time, easy
for longer, hard sooner, or with a rest every third level.

**See how hard they are** plays every level as it stands and changes nothing.
**Tune every level** plays each battle many times with the game's own rules,
on the level's own hills and slopes. It makes the enemy bigger or smaller
until the level is won about that often. Your own army isn't touched, and one
Undo puts every enemy back. The chart shows three lines:

- **Meant to be**: what you asked for.
- **Marches at the enemy**: won by a player who sends everybody forward and
  does nothing clever.
- **Never gives an order**: won by a player who only watches. While this line
  is high too, somebody who has never played before still gets through.

No two battles go the same way: regiments don't all set off at once, and
blows land well or badly, just as in the game. The Studio plays these battles
by itself, so they aren't people's. A person who flanks well or holds a hill
does better than either line. Watch a few people play, and move the two
sliders when it is too easy or too hard for them.

Five big battles take about a minute to tune, and the bar shows which level it
is on. Each one is played about a hundred times, which says how often it is
won to within five or ten. So two levels in a row that are meant to be nearly
as hard can still come out the other way round. Press it again and it goes on
from what it knows, or set the first and the last level further apart.

A level you change says **Changed** until it is tuned again. To set one level
apart from the climb, such as an easy one after a hard one, pick it and use
**Set for this level**.

## In the game

When a battle is won the end screen has **Next level**, and when it is lost,
**Try again**. After the last level the player can start over. The game
begins in the first level unless it has a scene of its own to begin in, such
as a menu.

Levels can look different. Change the light, the weather or what stands on
the ground in each scene as you would in any other.

```cashel-call
{
  "space": "3d",
  "tool": "read_levels",
  "arguments": {},
  "expect": {"says": "no battle yet", "changes": false}
}
```

```cashel-call
{
  "space": "3d",
  "tool": "set_level",
  "arguments": {"level": 2, "move": "earlier"},
  "expect": {"stops": "battle"}
}
```

```cashel-call
{
  "space": "3d",
  "tool": "tune_levels",
  "arguments": {"first": 95, "last": 40, "shape": "steady"},
  "expect": {"stops": "battle"}
}
```
