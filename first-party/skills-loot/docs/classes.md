# Classes

A class is what a hero can be, or a kind of foe: knight, pilot, goblin
archer.

- **Abilities it knows from the start** need no skill.
- **Skill trees it may learn from** keeps a mage out of the knight's tree.
  With none named, every tree is open.
- **What it starts with** goes in a new hero's bag, and what can be worn is
  put on.
- **Stats of its own** start higher or lower, or grow faster, than everyone
  else's. Pick the stat, type its numbers and press **Put in the list**. An
  empty box keeps the stat's own number.
- **Its looks** are its drawing, colour and picture on the class screen.
- **Players can pick it** is off for a kind of foe, or for something an
  ability brings into play, such as a turret. The class screen leaves it out.

A player with no class sees the class screen as the game begins, once the
book has more than one. Foes are given a class on
[Overview](overview.md#making-heroes-and-foes).

Foes need no skill trees and no starting items. A class with one or two
abilities and a few stats of its own is a whole foe. [How
strong](overview.md#making-heroes-and-foes) says whether one is part of a
crowd or a boss.

Above the form a hero of the class uses what it knows by level 10, one
ability after another.

Here a wolf becomes a level 5 beast, and each copy of it is up to 3 levels
higher:

```cashel-call
{
  "start": [
    { "edit": "create_scene", "scene": "woods", "name": "Woods" },
    { "edit": "create_object", "object": "wolf", "name": "Wolf", "parent": { "scene": "woods" } },
    { "edit": "replace_module", "module": "rpg_book", "source": "return { stats = { { id = \"health\", name = \"Health\", start = 60, each_level = 12, drives = \"max_health\" } }, classes = { { id = \"beast\", name = \"Beast\" } } }" }
  ],
  "tool": "give_hero",
  "arguments": { "object": "wolf", "class": "beast", "level": 5, "varies": 3 },
  "expect": { "changes": true, "game_has": "beast" }
}
```
