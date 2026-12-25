# Workshop screen

The screen players see at the bench, in one of five looks: Field, Sci-fi, Toy,
Pixel and Storybook. The weapon fills the screen, turns under a drag and wears
the build. Its slots run along underneath with what is on each. Picking a slot
shows every part that goes there, what each would change, and how to get the
ones that aren't theirs yet. Resting on a part tries it: the numbers show what
they were beside what they would be, and the bars move with them. A target 10
metres away has a mark where each of ten shots lands, with how high and wide they
spread and how many are on it. **Finishes** shows the weapon in each colour, and **Builds** holds the
ready-made ones with a code to share. It works with a mouse, a pad and touch. In
a flat game the build is laid out in its own side-on pictures, in the finish the
player picked.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "create_object", "object": "popgun", "name": "Popgun", "parent": {"scene": "main"}},
    {"edit": "attach_behaviour", "object": "popgun", "behaviour": "weapon", "kind": "weapon"},
    {"edit": "replace_module", "module": "weapon-kit", "source": "return {\n\tformat = 1,\n\tname = \"Toy shop\",\n\thealth = 100,\n\tslots = {\n\t\t{ id = \"sight\", name = \"Sight\" },\n\t\t{ id = \"magazine\", name = \"Magazine\" },\n\t},\n\tweapons = {\n\t\t{\n\t\t\tid = \"popgun\", number = 1, name = \"Popgun\", class = \"toy\", slots = { \"sight\", \"magazine\" },\n\t\t\tstats = { damage = 12, fire_rate = 300, magazine = 8, kick_up = 0.4 },\n\t\t\tlook = { object = \"popgun\" },\n\t\t},\n\t},\n\tparts = {\n\t\t{ id = \"bead\", number = 1, name = \"Bead sight\", slot = \"sight\", changes = { spread_aim = \"-20%\", aim_time = \"+0.05\" } },\n\t\t{ id = \"hopper\", number = 2, name = \"Dart hopper\", slot = \"magazine\", changes = { magazine = \"x2\", reload_time = \"+0.6\" } },\n\t},\n\tfinishes = {\n\t\t{ id = \"mint\", number = 1, name = \"Mint\", colours = { main = \"#8fe3c0\", second = \"#2f6f5e\" } },\n\t},\n\tbuilds = {\n\t\t{ id = \"big_fill\", name = \"Big fill\", weapon = \"popgun\", parts = { magazine = \"hopper\" } },\n\t},\n}\n"}
  ],
  "tool": "add_screen",
  "arguments": {"o_look": "toy", "o_opens": "anywhere"},
  "expect": {"changes": true, "game_has": "weapon-workshop"}
}
```

- **Players open it** at a bench, anywhere, or only when a script says so.
- **A build stays** with the weapon, so whoever picks it up gets it, or with
  the player, so it is on every one they pick up.
- **Levels** and **Money** name where the game keeps them, as the shared state
  and its field, such as `hero.coins`. Until then nothing waits for either.
- **Remembered next time** keeps what a player owns and built when they come
  back.
- **Its letters** are what its words are set in. Each look has a free font of
  its own, which is added to the game with the screen. Pick another, or the
  fonts the game has.

A game with no font shows no words on any of its screens. If the font a look
wants can't be fetched, as with no internet, the screen uses one the game has.
With none at all, the workshop adds plain pixel letters of its own.

It is an ordinary screen of the game, so change its page by hand as you like.
Its marked settings stay readable to this page. **Take it out** leaves the kit.

Its buttons have ids to style them by, and for a playtest to press: with the
kit's own ids, `ww-slot-sight`, `ww-part-bead`, `ww-empty-sight`,
`ww-finish-mint` and `ww-build-garden_party`.

```cashel-call
{
  "space": "3d",
  "start": [
    {"edit": "create_scene", "scene": "main", "name": "Main"},
    {"edit": "create_object", "object": "hero", "name": "Hero", "parent": {"scene": "main"}},
    {"edit": "set_setting", "target": {"on": "object", "object": "hero", "key": "player"}, "value": 1},
    {"edit": "replace_screen", "screen": "weapon-workshop", "source": "<div>The bench</div>"}
  ],
  "tool": "remove_screen",
  "arguments": {},
  "expect": {"says": "out of the game", "changes": true}
}
```
