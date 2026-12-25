# Design

Everything about one boat, with the boat afloat in a copy of your game
beside the sliders. The game itself changes only when you press **Put it
in the game**, and that is one change with one Undo.

Click the water to place her, or drag her handles to move and turn her.
Buttons in the view look at **Her side**, **Her bow**, **Off her bow** or
**From above**, whichever way she lies, and so do the keys 1 to 4 once you
click in it. **Her sizes** (S) marks her length, beam, height and how much
water she needs. **Hull** and **Sails** change her colours there, and the
colours further down the page follow.

Beam, hull depth, weight, keel, sails, mast, power, rudder and pump are
shares of what this kind of boat has at this size, where 100% is usual.
So a dinghy stretched to 8 m gets wider, heavier and more sail by itself,
and the sliders say how it differs from there.

## The hull

- **Size** and **Shape**. A round hull rolls gently, a deep V rises onto
  the water at speed, a flat one is steady and shallow, and two hulls or
  outriggers stand up best.
- **Weight in the keel** stands a sailing boat up straighter.
- **On deck** is what stands there, from an open deck to a sealed cabin
  that keeps the sea out when the boat rolls over.
- **Watertight holds** split the hull. A hole floods one hold at a time,
  and a boat with four holds may stay afloat with one full.

## Sails and motor

- **Rig** goes from a single sail to square sails on three masts.
- **Who trims the sails**: the crew do it by themselves, or the player
  hauls and eases them with two more keys.
- **Driven by** oars, an outboard, an inboard or a jet, or by nothing but
  the wind.
- **Stays where she is left** moors her when nobody has the helm. Beside a
  jetty or a quay she is tied up and keeps her place. Anywhere else she
  drops an anchor and swings on it. Off, she drifts away on the wind and
  the current.

## A design in words

Each design is also a line of words: a kind, then what is different about
it, split by commas. The assistant writes these, and so can you.

```text
sloop
cutter, length 16, sail 180, paint #1f5a3c
trawler, power 400, holds 5
```

Sizes are metres, weights kilograms, sails square metres and power
kilowatts. What you leave out follows the size.

Work a design out before you build it. It says what is wrong with the
boat too:

```cashel-call
{
  "tool": "read_design",
  "arguments": {"design": "dinghy, sail 14"},
  "expect": {"says": "Sailing dinghy", "changes": false}
}
```

Put it in the game:

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "sea", "name": "Sea"},
    {"edit": "create_object", "object": "ocean", "name": "Ocean", "parent": {"scene": "sea"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "water"}, "value": {"text": "ocean"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "shape"}, "value": {"text": "plane"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "ocean", "key": "scale"}, "value": {"vector3": [2000.0, 1.0, 2000.0]}}
  ],
  "tool": "build_boat",
  "arguments": {"design": "sloop, length 10, paint #1f5a3c", "name": "Kestrel"},
  "expect": {"says": "Kestrel, a 10 m sloop", "changes": true, "game_has": "kestrel"}
}
```

Building a boat of the same name again refits it where it lies. Anything
you hung on it yourself, such as a flag or a lamp, stays. Set `another`
to add a second boat with that name instead.
