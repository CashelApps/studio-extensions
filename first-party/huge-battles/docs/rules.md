# Rules

Pick a feel, or set the rules one by one.

| Feel | How it plays |
| --- | --- |
| Classic | Even weight on numbers, ground and nerve. |
| Quick | Over in two or three minutes: regiments break early and stay broken. |
| Grim | A long grind: tired soldiers, few routs and heavy losses. |
| Heroic | Charges and flank attacks decide it, and anything may happen. |

The rules are the killing pace, how fast regiments lose their nerve and
tire, how much flanks and high ground count, how often a regiment that ran
may come back, how much of an army is left when all of it breaks, and how
much luck there is. Every battle has luck of its own. Give **Luck's seed** a
number to have the same battle again each time, on every player's computer,
for as long as the player gives the same orders.

## Who leads

Each army is led by the player, by the computer, or by your own scripts.
The computer has four plans: hold its ground, march at the enemy, go round
both sides, or rush in. Armies on the same side don't fight each other.

**Waits for Begin** lets the player place their regiments before the fight.
Turn it off and the armies fight as soon as the scene opens.

```cashel-call
{
  "space": "3d",
  "tool": "set_battle",
  "arguments": {"feel": "heroic", "plan_2": "envelop", "name_2": "The Red Host"},
  "expect": {"changes": true, "game_has": "The Red Host"}
}
```
