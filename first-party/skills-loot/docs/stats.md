# Stats

A stat is a number every hero, foe and piece of gear can have more or less
of: strength, health, mana, luck, engine power, charm.

## How much of it there is

- **Everyone starts with** and **Each level adds** are the plain way.
- **Or a formula** works it out from other stats, such as
  `50 + 10 * vitality`. See [Formulas](formulas.md).
- **Never below** and **Never above** keep it in bounds, whatever is worn or
  learnt.

A class can start a stat higher or grow it faster on its own page.

## What it does

**It changes** says what the stat does in the game by itself:

| It changes | What happens |
| --- | --- |
| Nothing by itself | Only formulas and scripts use it. Strength is often one of these. |
| Health, Healing over time | The most health, and what comes back each second. |
| A bar, A bar's refill | The same for mana, energy or rage: name the bar. |
| Damage | How hard every hit lands, in percent. 100 is as made. |
| Defence | 100 halves every hit, 300 leaves a quarter. |
| Resistance | The share of one damage type kept off, in percent. |
| Speed | How fast its owner moves, in percent. |
| Critical chance, Critical damage | How often an ability lands a critical hit, and how much more it does. |
| Haste | How much sooner abilities are ready. |
| Life leech | The share of an ability's damage that comes back as health. |
| Luck | How much better the loot its owner earns is. |
| Experience gained | How much more experience its owner earns. |

The most health a bar shows is 999. What a hero or a boss has past that makes
each hit take less of it, so a boss with 5,000 health lasts as long as it
should.

## What players do with it

**Players may put stat points in it** puts a + beside it on the hero screen,
and **Each point adds** says how much. **The hero screen shows it** as a
number, in percent, or not at all.

The assistant can ask what any section's fields mean before it writes one:

```cashel-call
{
  "tool": "read_book",
  "arguments": { "section": "stats", "fields": true },
  "expect": { "changes": false, "says": "drives" }
}
```
