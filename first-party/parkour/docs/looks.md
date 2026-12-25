# Looks and sounds

Each move bends the body the character has, over whatever its clips play:
a slide lies back along the slope, a vault plants a hand on the very thing
it goes over, a wall run leans off the wall. It works on any model with arms
and legs, and needs no clips.

- **Poses its jumps** leaps with one knee up, kicks off a wall, and bends its
  knees as it lands, deeper the further it fell. It keeps the model's own jump
  clip underneath. Turn it off for a character whose own jump should show.
- **Flips** turns the character over in the air as it jumps off a wall or a
  line, jumps again in the air or lets go of a rope. It waits until there is
  height to finish the turn. **sometimes** is about half of those jumps, and
  **always** is every one. The realistic style never flips unless you ask.
- **Pose strength** at 1 is the whole pose. Less keeps some of the clip.
- **Full hands** come before looking round. A character that turns its back
  towards where it looks faces the way it goes while it holds a rope, a
  handle or a ledge, and looks round again after.
- **Arms** at 1 lift as far as each move takes them. If a coat or a pair of
  sleeves stretches as they lift, try 0.5: its arms stay nearer its side, and
  it hangs from a zipline's handle by two straps.
- **Its own clips** plays a clip of the model's instead. Name each as
  `move=clip`, such as `slide=Slide_Loop, vault=Vault`. The moves are slide,
  vault, wall_run, wall_climb, zipline, grapple, rail, roll and dash.
- **Rope**, **handle** and **mark** change the grapple's rope, the zipline
  handle, and the ring on what the rope would take hold of.
- **Dust** and **Sparks** name the objects whose particles puff at its feet.
  Change those two objects to change the effect for every character at once.
- **Streaks of air** and **Camera shake** come in at speed and on hard
  landings. Turn shake to 0 for players who feel ill from it.
- Each move has a **sound** of its own. A slide's, a rail's and a zipline's
  loop, and rise with its speed.

None of this changes the game's rules, so a game plays the same without it.
Take the Parkour looks behaviour off a character that has its own.
