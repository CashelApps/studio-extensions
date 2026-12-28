# How it works

1. **Walk up to a bench.** Its lamp comes on. Press **Work on your weapon**: B,
   or up on a pad.
2. **Take the weapon apart.** It turns on the bench with a mark at each slot.
   Pick one to see every part that goes there and what each would change.
3. **Colour it.** A finish goes on all of it at once.
4. **Go and use it.** The build is on the weapon in their hands. Its sights
   come up to the eye, and it kicks, sways and reaches as built.

In a match, everyone sees everyone's parts and finish. A build travels as a few
letters, so it costs next to nothing to send, and weapons are put together a
few parts at a time, so ten full ones at the start of a match slow nobody down.
Players keep their builds for the match. In a game played alone, they keep them
for good.

## What it puts in the game

- **Workshop weapon** goes on each weapon, beside the engine's own `weapon`.
- **Workshop part** goes on each part's object.
- **Workshop player** goes on the player.
- **Workbench** goes on anything players walk up to.
- **Workshop find** goes on a part or a finish lying in the world.
- **Workshop blaster** fires a build in a flat game, which has no `weapon`.

The kit itself is the game's script module `weapon-kit`. Everything else reads
it, so one edit there changes every weapon.

## Why did a part come off?

The slot it was in went, a part it needed went, or a part that keeps it off
went on.
