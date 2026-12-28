# How soldiers look

In a 3D game each regiment is one object with the `ranks` behaviour, which
draws every soldier: they keep their places, march in step with the ground,
close up where one falls, and step up to the enemy they fight. The game
keeps one object for a regiment of two hundred, so it saves and plays online
as one.

A new battle draws plain figures in the army's colour: foot, riders,
machines, beasts and giants. Swap in your own when you have them.

## Your own soldiers

Make an object that looks like the soldier, turn its **Template** on so it
isn't in play itself, and give it one of these names:

- `figure_` and the kind, such as `figure_archers`, for that kind in every
  army.
- `figure_`, an army's colour and the kind, such as `figure_red_archers`, for
  that kind in one army alone. The armies are blue, red, gold and green. Use
  it when the two sides should look nothing alike, such as people against
  goblins.
- Any name, and ask the assistant to give it to a regiment.

New regiments of that kind wear the first two by themselves.

A model needs clips to move well. These names are found by themselves:
`idle`, `walk`, `run`, `attack`, `fire` and `death`. Anything else can be
named in the `ranks` settings. A model with no clips hops along like a toy
or a chess piece, which suits some games.

What a soldier carries has to be part of the model. An object hung on a
model's hand isn't drawn in the ranks.

A look every army shares takes the army's colour. It is laid over the whole
model except bare metal, so make cloth and shields light grey or white, and
keep skin covered: a face turns the army's colour too. A look for one army
keeps its own colours, so its faces, leather and wood stay as you made them.

## In a 2D game

Each regiment is a coloured block with its kind's mark, which widens, thins
and turns as the soldiers do. Give the object a picture of your own and that
is stretched instead.

## Thousands of them

The nearest soldiers are drawn whole and the rest as moving pictures of
themselves, so a crowd far away costs little. Cartoon and low-poly soldiers
show far off like any others. A soldier has no such picture, so in a big
battle the farthest of its kind aren't drawn, when it:

- has see-through or glowing parts;
- is partly lit and partly in flat, unlit colours;
- wears a toon, unlit or flat-shaded material of the game's in place of its
  model's own.

When a battle is still too much for a slow computer:

- raise **Soldiers to a figure** on its regiments: at 4, a quarter as many
  are drawn and the battle plays the same;
- lower the world's **Crowd people drawn**;
- turn off **Shadows** in the `ranks` of the regiments at the back.

A battle of more than a few thousand soldiers sets the first for itself.
