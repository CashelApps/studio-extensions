# Moves in words

A fighter's moves are one piece of text. The combo editor writes it, and so
can you, in **Its own moves** on the Melee fighter behaviour or in the
editor's **In words**.

```
start: light cut, heavy chop, special spin, run+light lunge;
cut: slash > light back, heavy chop;
back: backslash > light lunge;
lunge: thrust step 1.6;
chop: overhead damage 30 charge 0.8 armour;
spin: spin
```

- `start:` lists the first moves: a button, then the move it throws.
- Every other line is a move. After its name come the kind of blow, the
  numbers and marks that differ, and `>` with its follow-ups.
- Of the follow-ups that fit, the one that waits for the most is taken:
  `hit+heavy` before a plain `heavy`. Between equals it is the first written.
- `;` or a new line ends a move.

## Numbers

| Word | What it is |
| --- | --- |
| `wind`, `hit`, `rest` | Seconds before it can hit, that it can hit for, and before it is ready again |
| `damage` | Points it takes from something with 100 health |
| `reach`, `arc` | How far it reaches in metres, and how wide in degrees |
| `step` | How far it carries the fighter forward, or back below 0 |
| `push`, `lift` | How fast it throws what it hits back and up |
| `stun`, `stop` | Seconds what it hits can't act for, and that both freeze for as it lands |
| `balance`, `guard` | How hard it is to stay standing through, and the stamina it takes to block |
| `stamina` | What it costs to throw |
| `charge` | Seconds it can be held for, up to twice the damage |
| `hits` | How many times it can hit the same thing |
| `chain` | Seconds after it ends in which a follow-up still counts |

Reach and steps are written for a person 1.8 metres tall and grow or shrink
with the fighter, so one set serves a one-tile hero and a giant.

## Marks

`armour` (hits don't stop it), `unblockable`, `breaks` (blocking it breaks
the guard), `down` (knocks down), `floor` (can hit someone lying down),
`cancel` (a dodge or a block stops it before it hits) and `still` (it can be
walked round).

## When a follow-up counts

Put one or more of these before the button, joined with `+`: `run`, `air`,
`forward`, `back`, `side`, `block`, `dodge`, `perfect` (just dodged a blow at
the last moment), `parry`, `hit`, `blocked`, `behind`, `stunned`, `down` and
`low` (its target is nearly beaten). `parry+heavy launch` is the answer to a
parry.

The Studio reads the words for you and says what it didn't understand:

```cashel-call
{
  "tool": "check_moves",
  "arguments": { "moves": "start: light cut; cut: slsh > light cut" },
  "expect": { "changes": false, "says": "slash" }
}
```
