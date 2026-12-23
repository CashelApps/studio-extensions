# The kit's format

Everything the workshop knows about a game's weapons is in one table: the
kit. It is a script module called `weapon-kit`, so you can read it, change it
by hand and undo it like any other script. The rules that read it are in
`game/rules.luau`. They call nothing of Cashel's, use only `+ - * /`, floor,
min, max and square root, and give plain tables back, so they can be written
again for another engine. `format/vectors.json` has kits and builds with the
answers the rules must give for them.

As JSON, a kit is the same table with the same names.

```luau
return {
	format = 1,
	name = "Toy shop",
	health = 100,
	slots = {
		{ id = "sight", name = "Sight" },
		{ id = "barrel", name = "Barrel" },
	},
	weapons = {
		{
			id = "popgun", number = 1, name = "Popgun", class = "toy",
			slots = { "sight", "barrel" },
			stats = { damage = 12, fire_rate = 300, magazine = 8 },
			starts = { sight = "bead" },
			look = { object = "popgun", eye = { 0, 0.09, 0.2 } },
			mounts = { sight = { at = { 0, 0.06, 0.02 } } },
		},
	},
	parts = {
		{ id = "bead", number = 1, name = "Bead sight", slot = "sight",
			changes = { spread_aim = "-20%" } },
	},
	finishes = {
		{ id = "mint", number = 1, name = "Mint",
			colours = { main = "#8fe3c0", second = "#2f6f5e" } },
	},
	builds = {
		{ id = "neat", name = "Neat", weapon = "popgun", parts = { sight = "bead" } },
	},
}
```

An id is lower-case letters, digits and `_`, starting with a letter, at most
40 long. A kit holds at most 64 weapons, 32 slots, 512 parts, 64 finishes and
128 builds.

## The kit itself

| Key | What it is |
| --- | --- |
| `format` | 1. |
| `name` | A name for the kit. |
| `health` | The health a usual enemy has, which times to bring one down are worked out from. 100 when left out. |
| `slots` | The places a part can go, in the order the bench lists them: an `id` and a `name` each. |
| `ratings` | Your own bars for the bench in place of the usual nine: an `id`, a `name` and `of`, a list of what each is worked out from. |

## A weapon

| Key | What it is |
| --- | --- |
| `id`, `number`, `name` | Its number is its own for good, from 1 to 1023: saves and share codes keep it, so never give it to another weapon. |
| `about` | A line for players. |
| `class`, `tags` | Words a part can fit, such as `rifle`. |
| `slots` | The slots it has, at most 8 with those its parts add. |
| `stats` | Its numbers before any part. [Every number](numbers.md) lists them; one left out has the usual. |
| `starts` | The parts it comes with, by slot. |
| `finish` | The finish it comes in. |
| `mounts` | Where each slot is on it: `at`, metres from its middle, `turn`, degrees, and `size`; or `point`, a piece of its model to follow. |
| `look` | What draws it, below. |

## A part

| Key | What it is |
| --- | --- |
| `id`, `number`, `name`, `about`, `tags` | As a weapon's. |
| `slot` | The slot it goes in. |
| `fits` | Weapon ids, classes or tags it goes on. Left out, it goes on all that have the slot. |
| `changes` | What it does to each number, below. |
| `needs` | Parts or tags that must be on too. Any part that has the word will do. |
| `blocks` | Parts, tags or slots it can't share a weapon with. |
| `adds` | Slots it brings, such as a rail that holds a light. |
| `mounts` | Where the slots it adds are, from its own middle. |
| `for_looks` | True for one that is meant to change nothing. |
| `unlock` | How a player gets it: `{ level = 5 }`, `{ price = 200 }` or `{ find = true }`. Left out, everyone has it. |
| `look` | What draws it, below. |

## Changes

| Written | What it does |
| --- | --- |
| `"+5"`, `"-0.5"` | Adds or takes away. |
| `"+20%"`, `"-10%"` | Adds or takes a share. |
| `"x2"` | Multiplies. |
| `"=4"` | Sets it. |
| `true`, `false`, `"burst"` | Sets one that isn't a number. |

For each number, every part that sets it goes first, then every part that adds,
then every share and multiple. If two parts set it, the one in the later slot
counts. The answer is held to the number's range and rounded to its step. So
the order a player puts parts on never matters.

## A finish and a build

A finish has `colours` (`main`, `second` and `glow`, as `#RRGGBB`), how strong
its `glow` is, a `material` of the game's to wear under them, `slots`, which
of a model's own materials take which of the game's (such as `"0, 3: brass"`),
and an `unlock`. A build has a `weapon`, its `parts` by slot, a `finish` and a
line `about` it.

## What draws each

`look` is the one place that names things of the game's:

| Key | What it is |
| --- | --- |
| `object` | The object that is the weapon, or that is copied for a part. |
| `second` | For a weapon the workshop drew, the piece in its second colour. |
| `eye` | Where the eye goes when aiming, from its middle. |
| `at`, `turn`, `size` | Moves a part's model on the place it goes. |
| `paint` | Which of the finish's colours a part takes: `main` or `second`. Left out, it keeps its own. |
| `overlay` | True for a sight that fills the screen when aiming, as a scope does. |
| `picture` | In a flat game, the asset that is its side-on picture, muzzle to the right. |
| `wide`, `tall` | How many metres the picture is across and up. |
| `mid` | Where the picture's middle is: metres ahead of and above where it is held. |
| `views`, `dots` | How many views stand side by side in a picture the workshop drew, and the dots across and up in each: as it looks, its light and shade, then a white shape for each colour a finish gives it. |
| `shape` | The numbers the workshop drew it from, so it can be drawn again. |

Another engine reads the rest as it is and gives `look` its own meaning.

## Saves and share codes

A build is saved as numbers: the weapon's, the finish's (0 for none), and for
each slot the part's (0 for empty). The slots go in one order that never
depends on what is on the weapon: its own, then those the parts that go in
them add, then those those add.

A share code is the same numbers, two letters each, from
`0123456789ABCDEFGHJKMNPQRSTVWXYZ`, high digit first, with empty slots at the
end left off. Two more letters come last to catch a slip: start at 7, and for
the letter with value `v` at place `i` (from 1), where the first letter of the
alphabet counts as 1, make it `(sum × 33 + v + i) mod 1021`. Reading one back,
spaces, dashes and small letters don't matter, `I` and `L` are read as `1`,
and `O` as `0`.

A part goes in one slot only, so its number says where it goes, and a code
still reads right when you move a weapon's slots about. A number whose thing
has gone from the kit is left off. So is a part that can't be on that weapon
any more.
