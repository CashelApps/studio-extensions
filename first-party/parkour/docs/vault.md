# Vault

The character goes over what it runs into, when that is low enough and thin
enough, and keeps its speed. It climbs onto what is too deep to clear.

The page shows a copy of your character going over a block and up onto a deep
one, live. The yellow outline is the biggest block it can go over.

- **When** chooses between vaulting whatever it runs into, and only on the
  jump key.
- **Highest** and **Deepest** are the biggest thing it clears, for a person
  1.8 m tall.

Pressing jump just as a vault begins is a perfect vault, which gives a
little extra speed.

Running into a parapet never throws the character off a roof. Where the drop
behind something is long, it only goes over when the player presses jump: how
long is `vault_drop` in [Tuning](tuning.md#vault). Give a wall the **Parkour
surface** behaviour with Can be vaulted off to keep players from going over it
at all, such as at the edge of the map.

A player who runs up to a car means to get in, so a car people drive is only
vaulted by a jump at it. Giving a character parkour sets that on the cars the
game has. On one added later, set the same behaviour's Can be vaulted to
jump.
