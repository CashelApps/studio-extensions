# Soldiers

The army book has sixteen kinds. Their names say how they fight, not what
they look like: `heavy cavalry` can be knights, tanks or beetles.

| Kind | How it fights |
| --- | --- |
| Militia | Cheap and shaky. Fills a line. |
| Swordsmen | Steady hand to hand fighters. |
| Spearmen | Hold a line and stop cavalry. |
| Pikemen | Deep, slow, and deadly from the front. |
| Heavy infantry | Armoured shock troops. |
| Archers | Long volleys, weak up close. |
| Crossbowmen | Slow shots that go through armour. |
| Skirmishers | Loose, quick, and gone before you reach them. |
| Light cavalry | Fast flankers and hunters of archers. |
| Heavy cavalry | One great charge that breaks a flank. |
| Gunners | Short, frightening volleys. |
| Riflemen | Long range fire from loose cover. |
| Artillery | Few, slow, and felt across the field. |
| Beasts | Big animals that trample and terrify. |
| Giants | A handful that take a whole regiment to bring down. |
| Horde | A tide with no nerves and no plan. |

Pick a kind on the page and the view stands a new regiment of it in your
game, in the look your own soldiers have. Click the ground to stand it
somewhere else, choose its army, its formation and how many, then press
**Make it in the game**.

## Your own kind

Give it a name and the kind it starts from, then say what differs. The
sliders are per cent of the one it starts from. For exact numbers, write
them as a list: `attack 55, armour 70, morale 90, soldiers 60`.

What a kind has: soldiers, attack, defence, armour, damage, pierce, health,
reach, walk, run, charge, brace, morale, stamina, range, accuracy, reload,
ammo, blast, file, rank and fear. Speeds are metres a second, distances are
metres, and reload is seconds.

It is kept with the battle in your game, so it goes where the game goes. Use
its name anywhere a kind is asked for. Changing it changes every regiment of
that kind. A kind a regiment still uses can't be taken out of the book.

```cashel-call
{
  "space": "3d",
  "tool": "make_soldiers",
  "arguments": {"name": "royal guard", "like": "heavy_infantry", "stats": "attack 58, morale 95, soldiers 60"},
  "expect": {"says": "oyal guard", "changes": true, "game_has": "royal guard like heavy infantry"}
}
```
