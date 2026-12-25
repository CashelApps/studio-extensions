-- Skills and Loot: the rules of a role-playing game, worked out from one
-- book of plain data: its stats, levels, classes, skill trees, abilities,
-- rarities, affixes, items and loot tables. The game and the Studio's
-- popup read the book with this same file, so what the popup says a hero
-- or a drop will be is what play gives.
--
-- Nothing here calls the game: every function takes what it needs and
-- answers plain values, and chance comes from a `random` the caller hands
-- in, so the same rules can be carried to anything that runs Luau.
--
-- A book is a table of lists, one for each section below, whose entries
-- have an `id` of lower-case letters, digits and `_`. `Rules.read(book)`
-- checks it once and answers what the rest works from; an entry it can't
-- use is left out and said in `problems`, so a slip in the book costs that
-- entry and never the game. Beside its lists a book has `levels`, how a
-- hero grows; `flat`, true in a 2D game; and `last`, the highest number an
-- entry taken out of each list had, so no later one is given it.

local Rules = {}

-- The book's form, for a later version to read older books by.
Rules.VERSION = 1

local MANY = 1e9

-- What a stat can change in the game by itself, in the order the popup
-- lists them. A stat that drives nothing still counts in formulas, and a
-- game's own scripts read it with `Rpg.stat`.
Rules.DRIVES = {
	{ "nothing", "Only what formulas and scripts make of it." },
	{ "max_health", "The most health its owner has." },
	{ "health_regen", "Health that comes back each second." },
	{ "max_bar", "The most of the bar named in `bar`, such as mana." },
	{ "bar_regen", "How much of the bar named in `bar` comes back each second." },
	{ "damage", "How hard every hit lands, in percent: 100 is as made." },
	{ "defence", "How much of every hit is kept off: 100 halves it, 300 leaves a quarter." },
	{ "resist", "How much of the damage type named in `against` is kept off, in percent." },
	{ "speed", "How fast its owner moves, in percent: 100 is as made." },
	{ "crit_chance", "How often an ability lands a critical hit, in percent." },
	{ "crit_damage", "How much more a critical hit does, in percent." },
	{ "haste", "How much sooner abilities are ready again, in percent." },
	{ "leech", "How much of an ability's damage comes back as health, in percent." },
	{ "luck", "How much better the loot its owner earns is, in percent." },
	{ "xp_gain", "How much more experience its owner earns, in percent." },
}

-- What an ability does, in the order the popup lists them.
Rules.KINDS = {
	{ "shot", "Fires something that flies: a fireball, an arrow, a rocket." },
	{ "area", "Strikes a place in reach: a meteor, a trap, a rain of arrows." },
	{ "around", "Strikes everything round its user: a shockwave, a nova." },
	{ "cone", "Strikes what is in front: a cleave, a breath of fire." },
	{ "chain", "Strikes the nearest foe and jumps on to more: lightning." },
	{ "self", "Heals or strengthens its user, and friends within its radius." },
	{ "dash", "Throws its user forward, striking what it passes." },
	{ "summon", "Brings an object into play beside its user." },
	{ "own", "Only shows where, if it has a radius: one of the game's own scripts hears `ability_used` and does the rest." },
}

-- Each section's fields: its name, what it holds, what it is when left
-- out, its least and most, then what it is for. What it holds is one of
--   id        its own name, unique in its section
--   text      words
--   number    a number; whole, a whole one
--   yes       true or false
--   formula   a number or a sum of stats, such as "10 + 2 * mind"
--   colour    "#rrggbb"
--   choice    one of a list
--   ref       the id of an entry of a section; refs, a list of them
--   amounts   a number for each of some entries of a section
--   gives     a list of what it gives (`GIVES`)
--   drops     a list of what a loot table drops (`DROPS`)
--   object    the id of one of the game's objects
--   asset     the id of one of the game's pictures or sounds
--   place     { across, down } on the tree, from 1
--   list      a list of entries with fields of their own
local GIVES = {
	{ "stat", "ref", nil, "stats", about = "The stat it changes." },
	{ "ability", "ref", nil, "abilities", about = "The ability it teaches, or changes with `change`." },
	{ "change", "choice", "", { "", "cost", "cooldown", "cast", "reach", "radius", "amount", "shots", "pierces", "lasts", "jumps", "push" }, about = "Which number of the ability it changes; empty teaches the ability." },
	{ "add", "number", 0, -MANY, MANY, about = "How much it adds, for each rank." },
	{ "percent", "number", 0, -100, 10000, about = "How much it adds in percent, for each rank." },
}
local DROPS = {
	{ "item", "object", "", about = "The item it drops, by its object's id." },
	{ "table", "ref", nil, "loot", about = "Another loot table to roll instead of an item." },
	{ "from", "whole", 1, 1, 100000, about = "The fewest it drops." },
	{ "to", "whole", 0, 0, 100000, about = "The most it drops; 0 is as many as `from`." },
	{ "weight", "number", 10, 0, 1e6, about = "How often it is picked against the table's others: twice the weight, twice as often." },
	{ "needs_level", "whole", 0, 0, 100000, about = "The level the drop starts at." },
	{ "rarity", "ref", nil, "rarities", about = "The least rarity rolled gear has." },
}

Rules.SECTIONS = {
	{
		name = "stats",
		one = "stat",
		fields = {
			{ "id", "id", about = "What formulas and scripts call it, such as `strength`." },
			{ "n", "whole", 0, 0, 20, about = "Its number in saved heroes, given once and kept." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "short", "text", "", 6, about = "Three letters or so for tight places, such as `STR`." },
			{ "about", "text", "", 200, about = "What it does, for its tooltip." },
			{ "start", "number", 0, -MANY, MANY, about = "What everyone starts with." },
			{ "each_level", "number", 0, -MANY, MANY, about = "What each level after the first adds." },
			{ "formula", "formula", "", about = "Works it out from `level` and other stats instead of `start` and `each_level`, such as `50 + 10 * vitality`." },
			{ "least", "number", 0, -MANY, MANY, about = "It never falls below this." },
			{ "most", "number", MANY, -MANY, MANY, about = "It never rises above this." },
			{ "raise", "yes", false, about = "Whether a player may put stat points in it." },
			{ "raise_by", "number", 1, 0, MANY, about = "What each stat point adds." },
			{ "drives", "choice", "nothing", "DRIVES", about = "What it changes in the game by itself." },
			{ "bar", "text", "", 32, about = "The bar it drives, such as `mana`: the `name` of a stat behaviour." },
			{ "against", "text", "", 24, about = "The damage type it resists, such as `fire`." },
			{ "shown", "choice", "number", { "number", "percent", "hidden" }, about = "How the character screen writes it." },
			{ "colour", "colour", "#d8c08a", about = "Its colour on screens." },
			{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
		},
	},
	{
		name = "classes",
		one = "class",
		fields = {
			{ "id", "id", about = "What scripts call it, such as `knight`." },
			{ "n", "whole", 0, 0, 999, about = "Its number in saved heroes, given once and kept." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "about", "text", "", 200, about = "What it is like to play." },
			{ "stats", "amounts", nil, "stats", about = "What it starts with, in place of the stat's own `start`." },
			{ "each_level", "amounts", nil, "stats", about = "What each level adds, in place of the stat's own." },
			{ "trees", "refs", nil, "trees", about = "The skill trees it may learn from; none is all of them." },
			{ "abilities", "refs", nil, "abilities", about = "The abilities it knows from the start." },
			{ "items", "words", nil, about = "The objects it starts with in its pack, by their ids; what can be worn is put on." },
			{ "playable", "yes", true, about = "Whether players may pick it. Off for a kind of foe, or a helper an ability summons." },
			{ "colour", "colour", "#d8c08a", about = "Its colour on screens." },
			{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
			{ "picture", "asset", "", about = "Its picture on screens." },
		},
	},
	{
		name = "trees",
		one = "skill tree",
		fields = {
			{ "id", "id", about = "What scripts call it, such as `blades`." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "about", "text", "", 200, about = "What the tree is good at." },
			{ "colour", "colour", "#d8c08a", about = "Its colour on screens." },
			{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
			{
				"skills",
				"list",
				nil,
				one = "skill",
				about = "The skills on it.",
				fields = {
					{ "id", "id", about = "What scripts call it, such as `keen_edge`." },
					{ "n", "whole", 0, 0, 120, about = "Its number in saved heroes, given once and kept." },
					{ "name", "text", "", 40, about = "What players read." },
					{ "about", "text", "", 200, about = "What it does, in the game's own words; what it gives is listed under it." },
					{ "at", "place", nil, about = "Where it stands on the tree: { across, down }, from 1." },
					{ "ranks", "whole", 1, 1, 9, about = "How many times it can be learnt." },
					{ "cost", "whole", 1, 0, 99, about = "Skill points each rank costs." },
					{ "needs", "refs", nil, "skills", about = "The skills learnt before it; lines on the tree join them." },
					{ "needs_level", "whole", 0, 0, 100000, about = "The level it opens at." },
					{ "needs_points", "whole", 0, 0, 999, about = "The points spent in this tree before it opens." },
					{ "gives", "gives", nil, about = "What each rank gives." },
					{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
					{ "picture", "asset", "", about = "Its picture." },
				},
			},
		},
	},
	{
		name = "abilities",
		one = "ability",
		fields = {
			{ "id", "id", about = "What scripts call it, such as `fireball`." },
			{ "n", "whole", 0, 0, 999, about = "Its number in saved heroes, given once and kept." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "about", "text", "", 200, about = "What it does, for its tooltip." },
			{ "kind", "choice", "shot", "KINDS", about = "How it works." },
			{ "amount", "formula", "10", about = "The damage each hit does, or the health it heals: a number or a sum of stats, `level` and `weapon` (the worn weapon's damage)." },
			{ "heals", "yes", false, about = "Whether `amount` heals instead of hurting." },
			{ "targets", "choice", "", { "", "foes", "friends" }, about = "Whom it reaches; empty is foes, or friends for one that heals." },
			{ "type", "text", "", 24, about = "The type of its damage, such as `fire`, for stats that resist it." },
			{ "cost", "number", 0, 0, 1e6, about = "What it takes from the bar named in `bar`." },
			{ "bar", "text", "", 32, about = "The bar it spends, such as `mana`; empty is the first bar a stat drives." },
			{ "cooldown", "number", 1, 0, 3600, about = "Seconds before it is ready again." },
			{ "cast", "number", 0, 0, 30, about = "Seconds of winding up before it goes off; being hit doesn't stop it." },
			{ "reach", "number", 8, 0, 1000, about = "How far it goes, in tiles (metres in 3D)." },
			{ "radius", "number", 0, 0, 200, about = "How wide it strikes: a blast's size, or a shot's own when it bursts." },
			{ "angle", "number", 90, 1, 360, about = "How wide a cone is, in degrees." },
			{ "speed", "number", 14, 0.1, 500, about = "How fast a shot flies or a dash goes, in tiles a second." },
			{ "shots", "whole", 1, 1, 24, about = "How many shots go at once, or how many times an area strikes." },
			{ "spread", "number", 12, 0, 360, about = "Degrees between two shots of one go." },
			{ "homing", "number", 0, 0, 1, about = "How hard a shot turns towards a foe: 0 flies straight, 1 never misses." },
			{ "pierces", "whole", 0, 0, 100, about = "How many foes a shot goes through." },
			{ "jumps", "whole", 3, 0, 30, about = "How many more foes a chain reaches." },
			{ "lasts", "number", 0, 0, 600, about = "Seconds an area stays and strikes again and again, or a summoned thing lives (0: for good)." },
			{ "every", "number", 0.5, 0.05, 60, about = "Seconds between two strikes of an area that lasts." },
			{ "falls", "yes", false, about = "Whether what an area strikes with is seen coming down from above, as a meteor is." },
			{ "push", "number", 0, -100, 100, about = "How hard it throws back what it strikes; below 0 pulls." },
			{ "effect", "object", "", about = "The lasting effect it gives whoever it reaches: an object with the effect behaviour." },
			{ "object", "object", "", about = "The game's own object it fires, lays down or summons, in place of the shared look." },
			{ "burst", "object", "", about = "The game's own object it shows where it strikes, in place of the shared flash." },
			{ "colour", "colour", "#ff8a3d", about = "The colour of its look." },
			{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
			{ "picture", "asset", "", about = "Its picture on the hotbar." },
			{ "sound", "asset", "", about = "The sound as it goes off." },
			{ "hit_sound", "asset", "", about = "The sound as it strikes." },
			{ "clip", "text", "", 64, about = "The animation its user plays." },
			{ "needs_level", "whole", 0, 0, 100000, about = "The level it can first be used at." },
			{ "everyone", "yes", false, about = "Whether every hero knows it, whatever their class or skills." },
		},
	},
	{
		name = "buffs",
		one = "buff",
		fields = {
			{ "id", "id", about = "The id of the effect object that gives it, such as `battle_cry`." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "gives", "gives", nil, about = "What it gives while the effect lasts, for each stack." },
		},
	},
	{
		name = "rarities",
		one = "rarity",
		fields = {
			{ "id", "id", about = "What scripts call it, such as `rare`." },
			{ "n", "whole", 0, 0, 99, about = "Its number on saved gear, given once and kept." },
			{ "name", "text", "", 40, about = "What players read." },
			{ "colour", "colour", "#c9ccd2", about = "The colour of its names, frames and drops." },
			{ "weight", "number", 10, 0, 1e6, about = "How often gear rolls it against the others." },
			{ "affixes", "whole", 0, 0, 5, about = "How many affixes it rolls." },
			{ "power", "number", 1, 0.01, 100, about = "How many times the item's own damage and gives it has." },
			{ "beam", "yes", false, about = "Whether a drop of it stands in a beam of light." },
			{ "sound", "asset", "", about = "The sound as it drops." },
		},
	},
	{
		name = "affixes",
		one = "affix",
		fields = {
			{ "id", "id", about = "What scripts call it, such as `might`." },
			{ "n", "whole", 0, 0, 9999, about = "Its number on saved gear, given once and kept." },
			{ "name", "text", "", 40, about = "The word it puts on the item's name, such as `Mighty` or `of Might`." },
			{ "goes", "choice", "after", { "before", "after" }, about = "Whether the word goes before the item's name or after it." },
			{ "stat", "ref", nil, "stats", about = "The stat it gives." },
			{ "from", "number", 1, -MANY, MANY, about = "The least it rolls." },
			{ "to", "number", 1, -MANY, MANY, about = "The most it rolls." },
			{ "each_level", "number", 0, -MANY, MANY, about = "What each level of the item after the first adds to both." },
			{ "percent", "yes", false, about = "Whether it is in percent of the stat instead of points." },
			{ "on", "words", nil, about = "The kinds of item it rolls on, such as `weapon` or `ring`; none is all of them." },
			{ "weight", "number", 10, 0, 1e6, about = "How often it rolls against the others." },
			{ "needs_level", "whole", 0, 0, 100000, about = "The item level it starts at." },
		},
	},
	{
		name = "items",
		one = "item",
		fields = {
			{ "id", "id", about = "The id of the game's object with the item behaviour." },
			{ "name", "text", "", 40, about = "What players read; empty is the object's own name." },
			{ "about", "text", "", 200, about = "Words under its name on its tooltip." },
			{ "kind", "text", "", 24, about = "What it is, for affixes: `weapon`, `head`, `ring`." },
			{ "colour", "colour", "#c9d1da", about = "The colour of its drawing on screens." },
			{ "icon", "text", "", 24, about = "The drawing screens show for it when it has no picture, such as `flame` or `sword`; empty picks one that suits it." },
			{ "gear", "yes", true, about = "Whether each one rolls a rarity and affixes of its own. Off for potions, coins and materials." },
			{ "damage", "number", 0, 0, 1e6, about = "The damage a level 1 one adds to its holder's hits." },
			{ "damage_each_level", "number", 0, 0, 1e6, about = "What each level of the item after the first adds to it." },
			{ "gives", "gives", nil, about = "What it gives while worn, before its affixes." },
			{ "gives_each_level", "number", 0, 0, 1000, about = "How much each level of the item after the first adds to what it gives, in percent." },
			{ "needs_level", "whole", 0, 0, 100000, about = "The level a hero needs before it counts." },
			{ "classes", "refs", nil, "classes", about = "The classes it counts for; none is all of them." },
			{ "rarity", "ref", nil, "rarities", about = "A rarity it always has, for a named treasure." },
			{ "price", "number", 0, 0, 1e9, about = "What a level 1 one of the first rarity is worth." },
		},
	},
	{
		name = "loot",
		one = "loot table",
		fields = {
			{ "id", "id", about = "What treasure and other tables call it, such as `goblin`." },
			{ "name", "text", "", 40, about = "What the popup calls it." },
			{ "xp", "formula", "", about = "The experience for beating or opening what holds it: a number or a sum of `level`, its level." },
			{ "rolls", "whole", 1, 0, 50, about = "How many times it picks from `drops`." },
			{ "nothing", "number", 0, 0, 1e6, about = "The weight of picking nothing." },
			{ "always", "drops", nil, about = "What it always drops." },
			{ "drops", "drops", nil, about = "What each roll picks one of." },
		},
	},
}

-- The numbers each piece of gear keeps for itself, in the order an item
-- type declares them.
Rules.NUMBERS = { "rarity", "level", "damage", "affix_1", "affix_2", "affix_3", "affix_4", "affix_5" }

-- How a hero grows, one entry rather than a list.
Rules.LEVELS = {
	{ "most", "whole", 50, 1, 100000, about = "The highest level." },
	{ "first", "number", 100, 1, MANY, about = "The experience the first level takes." },
	{ "growth", "number", 1.25, 1, 10, about = "How many times more each level takes than the one before." },
	{ "formula", "formula", "", about = "Works out what a level takes from `level` instead, such as `100 * level ^ 1.5`." },
	{ "skill_points", "whole", 1, 0, 99, about = "Skill points each new level gives." },
	{ "stat_points", "whole", 3, 0, 99, about = "Stat points each new level gives." },
	{ "start_skill_points", "whole", 0, 0, 999, about = "Skill points a new hero has." },
	{ "start_stat_points", "whole", 0, 0, 999, about = "Stat points a new hero has." },
	{ "heals", "yes", true, about = "Whether a new level fills health and bars." },
	{ "sound", "asset", "", about = "The sound of a new level." },
}

local SECTION = {}
for _, section in ipairs(Rules.SECTIONS) do
	SECTION[section.name] = section
end

-- The options of a `choice`: a list of words, or one of the lists above
-- by name.
local function options_of(options)
	if type(options) ~= "string" then
		return options
	end
	local words = {}
	for _, row in ipairs(Rules[options]) do
		table.insert(words, row[1])
	end
	return words
end
Rules.options_of = options_of

-- The fields of each row of a `gives` or a `drops` list.
function Rules.rows_of(kind)
	return if kind == "gives" then GIVES elseif kind == "drops" then DROPS else nil
end

----------------------------------------------------------------- formulas

-- What a formula may call, with how many values each takes.
local CALLS = {
	min = { 2, 8 },
	max = { 2, 8 },
	clamp = { 3, 3 },
	floor = { 1, 1 },
	ceil = { 1, 1 },
	round = { 1, 1 },
	sqrt = { 1, 1 },
	abs = { 1, 1 },
}
local POWER = { ["+"] = 1, ["-"] = 1, ["*"] = 2, ["/"] = 2, ["%"] = 2, ["^"] = 4 }
local MOST_FORMULA = 200

-- Reads a formula into the steps `work_out` runs, or nil and what is
-- wrong. `known` says which names it may use (nil: any).
function Rules.formula(text, known)
	if type(text) == "number" then
		return { text }
	end
	if #text > MOST_FORMULA then
		return nil, `it is longer than {MOST_FORMULA} characters`
	end
	local tokens = {}
	local at = 1
	while at <= #text do
		local space = string.match(text, "^%s+", at)
		if space then
			at += #space
		else
			local number = string.match(text, "^%d+%.?%d*", at) or string.match(text, "^%.%d+", at)
			local name = string.match(text, "^[%a_][%w_]*", at)
			if number then
				table.insert(tokens, tonumber(number))
				at += #number
			elseif name then
				table.insert(tokens, "$" .. name)
				at += #name
			else
				local mark = string.sub(text, at, at)
				if not string.find("+-*/^%(),", mark, 1, true) then
					return nil, `it can't read "{mark}"`
				end
				table.insert(tokens, mark)
				at += 1
			end
		end
	end
	if #tokens == 0 then
		return nil, "it is empty"
	end
	local steps = {}
	local next_token = 1
	local wrong = nil
	local sum
	local function value(depth)
		local token = tokens[next_token]
		if depth > 24 then
			wrong = wrong or "it is nested too deep"
			return
		end
		if type(token) == "number" then
			next_token += 1
			table.insert(steps, token)
		elseif token == "-" then
			next_token += 1
			sum(3, depth + 1)
			table.insert(steps, "neg")
		elseif token == "(" then
			next_token += 1
			sum(1, depth + 1)
			if tokens[next_token] ~= ")" then
				wrong = wrong or "a bracket is never closed"
			end
			next_token += 1
		elseif type(token) == "string" and string.sub(token, 1, 1) == "$" then
			local name = string.sub(token, 2)
			next_token += 1
			if tokens[next_token] == "(" then
				local takes = CALLS[name]
				if not takes then
					wrong = wrong or `there is no {name}(); it may call min, max, clamp, floor, ceil, round, sqrt and abs`
					return
				end
				next_token += 1
				local count = 0
				while not wrong and tokens[next_token] ~= ")" do
					sum(1, depth + 1)
					count += 1
					if tokens[next_token] == "," then
						next_token += 1
					elseif tokens[next_token] ~= ")" then
						wrong = wrong or "a bracket is never closed"
					end
				end
				next_token += 1
				if count < takes[1] or count > takes[2] then
					wrong = wrong or `{name}() takes {takes[1]}{if takes[1] == takes[2] then "" else " or more"} value{if takes[2] == 1 then "" else "s"}`
				end
				table.insert(steps, name .. "()" .. count)
			else
				if known and not known[name] then
					wrong = wrong or `there is no stat called {name}`
				end
				table.insert(steps, token)
			end
		else
			wrong = wrong or if token then `it doesn't expect "{token}" there` else "it ends too soon"
		end
	end
	function sum(least, depth)
		value(depth)
		while not wrong do
			local mark = tokens[next_token]
			local power = POWER[mark]
			if not power or power < least then
				return
			end
			next_token += 1
			-- `^` binds from the right: 2 ^ 3 ^ 2 is 2 ^ 9.
			sum(if mark == "^" then power else power + 1, depth + 1)
			table.insert(steps, mark)
		end
	end
	sum(1, 1)
	if not wrong and next_token <= #tokens then
		wrong = `it doesn't expect "{string.gsub(tostring(tokens[next_token]), "%$", "")}" there`
	end
	if wrong then
		return nil, wrong
	end
	return steps
end

local function finite(n)
	return if n == n and n < math.huge and n > -math.huge then n else 0
end

-- What a formula's steps come to, with `names` giving each name's number.
function Rules.work_out(steps, names)
	local stack = {}
	local top = 0
	for _, step in ipairs(steps) do
		if type(step) == "number" then
			top += 1
			stack[top] = step
		elseif step == "neg" then
			stack[top] = -stack[top]
		elseif string.byte(step) == 36 then
			top += 1
			stack[top] = names[string.sub(step, 2)] or 0
		elseif #step == 1 then
			local b = stack[top]
			top -= 1
			local a = stack[top]
			if step == "+" then
				a += b
			elseif step == "-" then
				a -= b
			elseif step == "*" then
				a *= b
			elseif step == "/" then
				a = if b == 0 then 0 else a / b
			elseif step == "%" then
				a = if b == 0 then 0 else a % b
			else
				a = a ^ b
			end
			stack[top] = finite(a)
		else
			local name, count = string.match(step, "^(%a+)%(%)(%d+)$")
			local first = top - tonumber(count) + 1
			local a = stack[first]
			if name == "min" or name == "max" then
				for i = first + 1, top do
					a = if name == "min" then math.min(a, stack[i]) else math.max(a, stack[i])
				end
			elseif name == "clamp" then
				a = math.max(stack[first + 1], math.min(stack[first + 2], a))
			elseif name == "floor" then
				a = math.floor(a)
			elseif name == "ceil" then
				a = math.ceil(a)
			elseif name == "round" then
				a = math.floor(a + 0.5)
			elseif name == "sqrt" then
				a = math.sqrt(math.max(0, a))
			else
				a = math.abs(a)
			end
			top = first
			stack[top] = a
		end
	end
	return finite(stack[1] or 0)
end

-------------------------------------------------------------- reading a book

-- The nearest of `words` to `word`, or nil when none is near: for "did you
-- mean".
local function near(word, words)
	local best, best_far = nil, 3
	for _, other in ipairs(words) do
		if math.abs(#other - #word) < best_far then
			local row = {}
			for j = 0, #other do
				row[j] = j
			end
			for i = 1, #word do
				local before = row[0]
				row[0] = i
				for j = 1, #other do
					local held = row[j]
					local same = string.byte(word, i) == string.byte(other, j)
					row[j] = math.min(row[j] + 1, row[j - 1] + 1, before + (if same then 0 else 1))
					before = held
				end
			end
			if row[#other] < best_far then
				best, best_far = other, row[#other]
			end
		end
	end
	return best
end
Rules.near = near

local function wrote(value)
	return if type(value) == "string" then `"{string.sub(value, 1, 40)}"` elseif type(value) == "table" then "a list" else tostring(value)
end

-- One field's value, checked: what to use, and what is wrong with what the
-- book gave, if anything.
local function checked(field, value, ids)
	local kind, default = field[2], field[3]
	if value == nil then
		return if kind == "refs" or kind == "words" or kind == "amounts" then {} else default
	end
	if kind == "id" then
		if type(value) == "string" and #value <= 64 and string.match(value, "^%l[%l%d_%-]*$") then
			return value
		end
		return nil, `is {wrote(value)}; an id is lower-case letters, digits and _, starting with a letter`
	elseif kind == "text" then
		local most = field[4] or 200
		if type(value) ~= "string" then
			return default, `is {wrote(value)}, not words`
		elseif #value > most then
			return string.sub(value, 1, most), `is longer than {most} characters`
		end
		return value
	elseif kind == "number" or kind == "whole" then
		if type(value) ~= "number" or value ~= value then
			return default, `is {wrote(value)}, not a number`
		end
		local n = math.max(field[4], math.min(field[5], value))
		if n ~= value then
			return n, `is {wrote(value)}; it goes from {field[4]} to {field[5]}`
		elseif kind == "whole" and n % 1 ~= 0 then
			return math.floor(n), `is {wrote(value)}, not a whole number`
		end
		return n
	elseif kind == "yes" then
		if type(value) ~= "boolean" then
			return default, `is {wrote(value)}, not true or false`
		end
		return value
	elseif kind == "formula" then
		if type(value) ~= "number" and type(value) ~= "string" then
			return default, `is {wrote(value)}, not a number or a formula`
		end
		return value
	elseif kind == "colour" then
		if type(value) == "string" and string.match(value, "^#%x%x%x%x%x%x$") then
			return string.lower(value)
		end
		return default, `is {wrote(value)}; a colour is # and six digits, such as "#3f8cff"`
	elseif kind == "choice" then
		local words = options_of(field[4])
		if table.find(words, value) then
			return value
		end
		local close = type(value) == "string" and near(value, words)
		return default, `is {wrote(value)}; {if close then `did you mean "{close}"?` else `it is one of {table.concat(words, ", ")}`}`
	elseif kind == "ref" then
		if type(value) == "string" and ids[field[4]][value] then
			return value
		elseif value == "" then
			return default
		end
		local words = {}
		for id in pairs(ids[field[4]]) do
			table.insert(words, id)
		end
		table.sort(words)
		local close = type(value) == "string" and near(value, words)
		return default, `names {wrote(value)}, which isn't in the book's {field[4]}{if close then `; did you mean "{close}"?` else ""}`
	elseif kind == "refs" or kind == "words" then
		if type(value) ~= "table" then
			return {}, `is {wrote(value)}, not a list`
		end
		local kept, wrong = {}, nil
		for _, word in ipairs(value) do
			if type(word) ~= "string" then
				wrong = wrong or `holds {wrote(word)}, not a name`
			elseif kind == "refs" and not ids[field[4]][word] then
				wrong = wrong or `names "{word}", which isn't in the book's {field[4]}`
			else
				table.insert(kept, word)
			end
		end
		return kept, wrong
	elseif kind == "amounts" then
		if type(value) ~= "table" then
			return {}, `is {wrote(value)}, not a number for each stat`
		end
		local kept, wrong = {}, nil
		for id, amount in pairs(value) do
			if type(amount) ~= "number" or amount ~= amount or math.abs(amount) > MANY then
				wrong = wrong or `has {wrote(amount)} for {tostring(id)}, not a number`
			elseif not ids[field[4]][id] then
				wrong = wrong or `names "{tostring(id)}", which isn't in the book's {field[4]}`
			else
				kept[id] = amount
			end
		end
		return kept, wrong
	elseif kind == "object" or kind == "asset" then
		if type(value) ~= "string" or #value > 64 then
			return default, `is {wrote(value)}, not the id of one of the game's {if kind == "object" then "objects" else "assets"}`
		end
		return value
	elseif kind == "place" then
		local x, y = nil, nil
		if type(value) == "table" then
			x, y = value[1], value[2]
		end
		if type(x) ~= "number" or type(y) ~= "number" or x < 1 or y < 1 or x > 24 or y > 24 then
			return nil, "is not { across, down }, each from 1 to 24"
		end
		return { x, y }
	end
	return value
end

local function list_of(value)
	return if type(value) == "table" then value else {}
end

-- Reads one entry by its section's fields into a new table, saying in
-- `say` what is wrong with it.
local function entry_of(fields, given, ids, say)
	local entry = {}
	local names = {}
	for _, field in ipairs(fields) do
		local name, kind = field[1], field[2]
		names[name] = true
		if kind == "gives" or kind == "drops" then
			local rows = {}
			if given[name] ~= nil and type(given[name]) ~= "table" then
				say(name, `is {wrote(given[name])}, not a list`)
			end
			for i, row in ipairs(list_of(given[name])) do
				if type(row) ~= "table" then
					say(name, `holds {wrote(row)}, not an entry`)
				else
					local kept = entry_of(if kind == "gives" then GIVES else DROPS, row, ids, function(part, wrong)
						say(`{name} {i}'s {part}`, wrong)
					end)
					if kind == "gives" and not kept.stat and not kept.ability then
						if not row.stat and not row.ability then
							say(`{name} {i}`, "gives neither a stat nor an ability")
						end
					elseif kind == "drops" and not kept.table and kept.item == "" then
						if not row.table then
							say(`{name} {i}`, "drops neither an item nor a table")
						end
					else
						table.insert(rows, kept)
					end
				end
			end
			entry[name] = rows
		elseif kind ~= "list" then
			local value, wrong = checked(field, given[name], ids)
			if wrong then
				say(name, wrong)
			end
			entry[name] = value
		end
	end
	for name in pairs(given) do
		if not names[name] then
			local words = {}
			for _, field in ipairs(fields) do
				table.insert(words, field[1])
			end
			local close = type(name) == "string" and near(name, words)
			say(tostring(name), if close then `isn't read; did you mean {close}?` else "isn't read")
		end
	end
	return entry
end

-- Gives every entry of `list` without a number of its own the first free
-- one, and says where two share one.
local function number_all(list, most, say)
	local taken = {}
	for _, entry in ipairs(list) do
		if entry.n > 0 then
			if taken[entry.n] then
				say(entry, `has the number {entry.n}, which {taken[entry.n]} has`)
				entry.n = 0
			else
				taken[entry.n] = entry.id
			end
		end
	end
	local free = 1
	for _, entry in ipairs(list) do
		if entry.n == 0 then
			while taken[free] do
				free += 1
			end
			if free > most then
				say(entry, `is past the {most} a book holds, and is left out`)
			else
				entry.n = free
				taken[free] = entry.id
			end
		end
	end
	for i = #list, 1, -1 do
		if list[i].n == 0 then
			table.remove(list, i)
		end
	end
end

local function by(list, key)
	local map = {}
	for _, entry in ipairs(list) do
		map[entry[key]] = entry
	end
	return map
end

-- Puts the stats in an order that works each out after the ones its
-- formula names, leaving out of formulas any that name themselves.
local function stat_order(stats, say)
	local order, state = {}, {}
	local map = by(stats, "id")
	local function visit(stat, trail)
		if state[stat.id] == "done" then
			return
		end
		if state[stat.id] == "open" then
			say(stat, "formula", `goes round in a circle: {trail}{stat.id}`)
			stat.steps = nil
			return
		end
		state[stat.id] = "open"
		if stat.steps then
			for _, step in ipairs(stat.steps) do
				local named = type(step) == "string" and string.byte(step) == 36 and map[string.sub(step, 2)]
				if named and stat.steps then
					visit(named, `{trail}{stat.id} → `)
				end
			end
		end
		state[stat.id] = "done"
		table.insert(order, stat)
	end
	for _, stat in ipairs(stats) do
		visit(stat, "")
	end
	return order
end

-- What an entry's id may be.
local ID = { "id", "id" }
-- What a book holds beside its lists.
local BESIDE = { levels = true, version = true, flat = true, last = true }

-- Reads a book: every section's entries checked and filled in, each
-- findable by its id and number, its formulas ready to work out, and
-- `problems`, a list of `{ section, id, field, says }` for what is wrong.
-- Never fails, whatever it is given.
function Rules.read(book)
	local given = list_of(book)
	local B = { problems = {}, given = given }
	local function problem(section, id, field, says)
		table.insert(B.problems, { section = section, id = id or "", field = field or "", says = says })
	end
	if type(book) ~= "table" then
		problem("book", nil, nil, "the book isn't a table")
	end

	-- Which entries each section has and the numbers they go by, before any
	-- is read: one may name others that come after it, and never one that is
	-- left out.
	local ids, numbers = { skills = {} }, {}
	local function list_ids(section, list, into)
		for i, entry in ipairs(list) do
			if type(entry) ~= "table" then
				problem(section, `#{i}`, nil, `is {wrote(entry)}, not an entry`)
			elseif type(entry.id) ~= "string" then
				problem(section, `#{i}`, "id", "has no id")
			elseif into[entry.id] then
				problem(section, entry.id, "id", "is in the book twice; the second is left out")
			else
				local id, wrong = checked(ID, entry.id)
				if id then
					into[id] = entry
				else
					problem(section, entry.id, "id", wrong)
				end
			end
		end
	end
	local function number_ids(section, fields, list, into)
		local rows = {}
		for _, entry in ipairs(list) do
			if type(entry) == "table" and entry.id ~= nil and into[entry.id] == entry then
				table.insert(rows, { id = entry.id, n = (checked(fields[2], entry.n)) })
			end
		end
		number_all(rows, fields[2][5], function(row, says)
			problem(section, row.id, "n", says)
		end)
		local kept = {}
		for _, row in ipairs(rows) do
			kept[row.id] = row.n
		end
		for id in pairs(into) do
			if not kept[id] then
				into[id] = nil
			end
		end
		numbers[section] = kept
	end
	for _, section in ipairs(Rules.SECTIONS) do
		local name = section.name
		ids[name] = {}
		if given[name] ~= nil and type(given[name]) ~= "table" then
			problem(name, nil, nil, `is {wrote(given[name])}, not a list`)
		end
		list_ids(name, list_of(given[name]), ids[name])
		if section.fields[2][1] == "n" then
			number_ids(name, section.fields, list_of(given[name]), ids[name])
		end
	end
	-- Every tree's skills are one numbered list, so a hero's ranks have one
	-- place each whatever tree they are in.
	local skill_fields = SECTION.trees.fields[#SECTION.trees.fields].fields
	local every = {}
	for _, tree in ipairs(list_of(given.trees)) do
		if type(tree) == "table" and tree.id ~= nil and ids.trees[tree.id] == tree then
			list_ids("skills", list_of(tree.skills), ids.skills)
			for _, skill in ipairs(list_of(tree.skills)) do
				table.insert(every, skill)
			end
		end
	end
	number_ids("skills", skill_fields, every, ids.skills)
	for name in pairs(given) do
		if not SECTION[name] and not BESIDE[name] then
			local words = { "levels" }
			for _, section in ipairs(Rules.SECTIONS) do
				table.insert(words, section.name)
			end
			local close = type(name) == "string" and near(name, words)
			problem(tostring(name), nil, nil, if close then `isn't a section of the book; did you mean {close}?` else "isn't a section of the book")
		end
	end

	local function read_list(section, fields, list, into)
		for _, one in ipairs(list) do
			if type(one) == "table" and one.id ~= nil and into[one.id] == one then
				local entry = entry_of(fields, one, ids, function(field, says)
					problem(section, one.id, field, says)
				end)
				if entry.name == "" then
					entry.name = Rules.plain_name(entry.id)
				end
				if numbers[section] then
					entry.n = numbers[section][entry.id]
				end
				table.insert(B[section], entry)
			end
		end
	end
	B.skills = {}
	for _, section in ipairs(Rules.SECTIONS) do
		B[section.name] = {}
		read_list(section.name, section.fields, list_of(given[section.name]), ids[section.name])
	end
	for _, tree in ipairs(B.trees) do
		local first = #B.skills
		read_list("skills", skill_fields, list_of(ids.trees[tree.id].skills), ids.skills)
		tree.skills = {}
		for i = first + 1, #B.skills do
			B.skills[i].tree = tree.id
			table.insert(tree.skills, B.skills[i])
		end
	end
	B.by = { skills = by(B.skills, "id") }
	B.numbered = { skills = by(B.skills, "n") }
	for _, section in ipairs(Rules.SECTIONS) do
		local list = B[section.name]
		B.by[section.name] = by(list, "id")
		if list[1] and list[1].n then
			B.numbered[section.name] = by(list, "n")
		else
			B.numbered[section.name] = {}
		end
	end
	B.levels = entry_of(Rules.LEVELS, list_of(given.levels), ids, function(field, says)
		problem("levels", nil, field, says)
	end)

	-- Formulas, each with the names it may use.
	local known = { level = true }
	local function steps_of(section, entry, field, names)
		if entry[field] == "" then
			return nil
		end
		local steps, wrong = Rules.formula(entry[field], names)
		if wrong then
			problem(section, entry.id, field, `"{entry[field]}": {wrong}`)
		end
		return steps
	end
	for _, stat in ipairs(B.stats) do
		known[stat.id] = true
	end
	for _, stat in ipairs(B.stats) do
		stat.steps = steps_of("stats", stat, "formula", known)
	end
	B.order = stat_order(B.stats, function(stat, field, says)
		problem("stats", stat.id, field, says)
	end)
	B.levels.steps = steps_of("levels", B.levels, "formula", { level = true })
	known.weapon = true
	for _, ability in ipairs(B.abilities) do
		ability.steps = steps_of("abilities", ability, "amount", known) or { 0 }
		if ability.targets == "" then
			ability.targets = if ability.heals or ability.kind == "self" then "friends" else "foes"
		end
	end
	for _, table_ in ipairs(B.loot) do
		table_.steps = steps_of("loot", table_, "xp", { level = true })
	end

	Rules.look_over(B, problem)
	return B
end

-- `rusty_sword` as a person would write it: "Rusty sword".
function Rules.plain_name(id)
	local words = string.gsub(id, "[_%-]+", " ")
	return (string.gsub(words, "^%l", string.upper))
end

-- What each entry says that is fine by itself but can't work with the
-- rest: a skill that nothing opens, a table that rolls itself.
function Rules.look_over(B, problem)
	for _, stat in ipairs(B.stats) do
		if (stat.drives == "max_bar" or stat.drives == "bar_regen") and stat.bar == "" then
			problem("stats", stat.id, "bar", `drives {stat.drives} but names no bar, such as "mana"`)
		elseif stat.drives == "resist" and stat.against == "" then
			problem("stats", stat.id, "against", 'drives resist but names no damage type, such as "fire"')
		end
		if stat.least > stat.most then
			problem("stats", stat.id, "least", "is above its most")
		end
	end
	local taken = {}
	for _, skill in ipairs(B.skills) do
		if skill.at then
			local place = `{skill.tree} {skill.at[1]} {skill.at[2]}`
			if taken[place] then
				problem("skills", skill.id, "at", `stands where {taken[place]} does`)
			end
			taken[place] = skill.id
		end
		if #skill.gives == 0 then
			problem("skills", skill.id, "gives", "gives nothing")
		end
		for _, need in ipairs(skill.needs) do
			if B.by.skills[need].tree ~= skill.tree then
				problem("skills", skill.id, "needs", `needs {need}, which is on another tree`)
			end
		end
	end
	-- Whether each skill can ever be learnt: what it needs must open first.
	local open, more = {}, true
	while more do
		more = false
		for _, skill in ipairs(B.skills) do
			if not open[skill.id] then
				local can = true
				for _, need in ipairs(skill.needs) do
					can = can and open[need]
				end
				if can then
					open[skill.id], more = true, true
				end
			end
		end
	end
	for _, skill in ipairs(B.skills) do
		if not open[skill.id] then
			problem("skills", skill.id, "needs", "can never be learnt: what it needs needs it back")
		end
		if skill.needs_level > B.levels.most then
			problem("skills", skill.id, "needs_level", `is above the highest level, {B.levels.most}`)
		end
	end
	for _, affix in ipairs(B.affixes) do
		if not affix.stat then
			problem("affixes", affix.id, "stat", "gives no stat")
		end
	end
	local most_affixes = 0
	for _, rarity in ipairs(B.rarities) do
		most_affixes = math.max(most_affixes, rarity.affixes)
	end
	if most_affixes > #B.affixes and #B.items > 0 then
		problem("rarities", nil, "affixes", `ask for {most_affixes} affixes, and the book has {#B.affixes}`)
	end
	for _, loot in ipairs(B.loot) do
		local seen, stack = { [loot.id] = true }, { loot }
		while #stack > 0 do
			local at = table.remove(stack)
			for _, rows in ipairs({ at.always, at.drops }) do
				for _, row in ipairs(rows) do
					if row.table == loot.id then
						problem("loot", loot.id, "drops", `rolls itself{if at == loot then "" else ` through {at.id}`}`)
					elseif row.table and not seen[row.table] then
						seen[row.table] = true
						table.insert(stack, B.by.loot[row.table])
					end
				end
			end
		end
	end
	local learnt = {}
	for _, class in ipairs(B.classes) do
		for _, id in ipairs(class.abilities) do
			learnt[id] = true
		end
	end
	for _, skill in ipairs(B.skills) do
		for _, give in ipairs(skill.gives) do
			if give.ability and give.change == "" then
				learnt[give.ability] = true
			end
		end
	end
	for _, ability in ipairs(B.abilities) do
		if not ability.everyone and not learnt[ability.id] then
			problem("abilities", ability.id, nil, "nobody learns it: teach it with a skill or a class, or set everyone")
		end
		if ability.kind == "summon" and ability.object == "" then
			problem("abilities", ability.id, "object", "summons nothing: name one of the game's objects")
		end
	end
end

------------------------------------------------------------------- levels

-- The experience `level` takes to finish; 0 at the highest.
function Rules.xp_for(B, level)
	local levels = B.levels
	if level >= levels.most then
		return 0
	end
	local xp = if levels.steps
		then Rules.work_out(levels.steps, { level = level })
		else levels.first * levels.growth ^ (level - 1)
	return math.max(1, math.min(MANY, math.floor(finite(xp) + 0.5)))
end

-- Adds experience: the level and what is in it then, and how many levels
-- that was.
function Rules.gain(B, level, xp, amount)
	local gained = 0
	xp += math.max(0, math.floor(amount + 0.5))
	while level < B.levels.most do
		local needs = Rules.xp_for(B, level)
		if xp < needs then
			break
		end
		xp -= needs
		level += 1
		gained += 1
	end
	if level >= B.levels.most then
		xp = 0
	end
	return level, math.min(xp, MANY), gained
end

-- The points a hero of `level` has had in all.
function Rules.points_at(B, level)
	local levels = B.levels
	return levels.start_skill_points + levels.skill_points * (level - 1), levels.start_stat_points + levels.stat_points * (level - 1)
end

------------------------------------------------------------- a hero's sheet

-- A hero is `{ level, class, raised = { stat = points }, ranks = { skill =
-- rank }, gear = { { id, numbers } }, buffs = { effect = stacks } }`; every
-- part but `level` may be left out.

-- What an affix's roll comes to on an item of `level`: `roll` is 0 to 999,
-- how good it is, so tuning the affix tunes every one already found.
function Rules.affix_value(affix, roll, level)
	local grown = affix.each_level * (math.max(1, level) - 1)
	local value = affix.from + (affix.to - affix.from) * roll / 999 + grown
	-- Whole when the book writes it whole, else to a tenth.
	if affix.from % 1 == 0 and affix.to % 1 == 0 then
		return math.floor(value + 0.5)
	end
	return math.floor(value * 10 + 0.5) / 10
end

-- A piece of gear's affixes from its own numbers: `{ affix, value }`.
function Rules.affixes_of(B, numbers)
	local found = {}
	for i = 1, 5 do
		local packed = numbers["affix_" .. i] or 0
		local affix = B.numbered.affixes[math.floor(packed / 1000)]
		if packed > 0 and affix and affix.stat then
			table.insert(found, { affix = affix, value = Rules.affix_value(affix, packed % 1000, numbers.level or 1) })
		end
	end
	return found
end

-- How many times its own `gives` a piece of gear has, by its rarity and
-- level.
local function gear_power(B, item, numbers)
	local rarity = B.numbered.rarities[numbers.rarity or 0]
	return (if rarity then rarity.power else 1) * (1 + item.gives_each_level / 100 * (math.max(1, numbers.level or 1) - 1))
end

-- Whether a hero may use an item yet, or why not.
function Rules.can_use(B, hero, item)
	if item.needs_level > hero.level then
		return false, `Needs level {item.needs_level}`
	end
	if #item.classes > 0 and not table.find(item.classes, hero.class or "") then
		local names = {}
		for _, id in ipairs(item.classes) do
			table.insert(names, B.by.classes[id].name)
		end
		return false, `Only for {table.concat(names, " or ")}`
	end
	return true
end

-- Works out a hero: `stats` by id, `weapon` (the worn weapon's damage),
-- `known` (the abilities they can use, in the book's order) and `changes`
-- (what skills change on each ability).
function Rules.sheet(B, hero)
	local level = hero.level or 1
	local class = B.by.classes[hero.class or ""]
	local add, percent, changes, taught = {}, {}, {}, {}
	local function give(gives, times)
		for _, one in ipairs(gives) do
			if one.stat then
				add[one.stat] = (add[one.stat] or 0) + one.add * times
				percent[one.stat] = (percent[one.stat] or 0) + one.percent * times
			end
			if one.ability then
				if one.change == "" then
					taught[one.ability] = true
				else
					local of = changes[one.ability] or {}
					changes[one.ability] = of
					local change = of[one.change] or { 0, 0 }
					of[one.change] = change
					change[1] += one.add * times
					change[2] += one.percent * times
				end
			end
		end
	end
	for id, rank in pairs(hero.ranks or {}) do
		local skill = B.by.skills[id]
		if skill and rank > 0 then
			give(skill.gives, math.min(rank, skill.ranks))
		end
	end
	for id, stacks in pairs(hero.buffs or {}) do
		local buff = B.by.buffs[id]
		if buff and stacks > 0 then
			give(buff.gives, stacks)
		end
	end
	local weapon = 0
	for _, piece in ipairs(hero.gear or {}) do
		local item = B.by.items[piece.id]
		if item and Rules.can_use(B, hero, item) then
			local numbers = piece.numbers or {}
			give(item.gives, gear_power(B, item, numbers))
			weapon += numbers.damage or 0
			for _, one in ipairs(Rules.affixes_of(B, numbers)) do
				local into = if one.affix.percent then percent else add
				into[one.affix.stat] = (into[one.affix.stat] or 0) + one.value
			end
		end
	end

	local stats = { level = level, weapon = weapon }
	for _, stat in ipairs(B.order) do
		local id = stat.id
		local value
		if stat.steps then
			value = Rules.work_out(stat.steps, stats)
		else
			local start = class and class.stats[id] or stat.start
			local grows = class and class.each_level[id] or stat.each_level
			value = start + grows * (level - 1)
		end
		value += (hero.raised and hero.raised[id] or 0) * stat.raise_by + (add[id] or 0)
		value *= 1 + (percent[id] or 0) / 100
		stats[id] = math.max(stat.least, math.min(stat.most, finite(value)))
	end

	local known = {}
	for _, ability in ipairs(B.abilities) do
		local has = ability.everyone or taught[ability.id] or (class and table.find(class.abilities, ability.id) ~= nil)
		if has and level >= ability.needs_level then
			table.insert(known, ability.id)
		end
	end
	return { stats = stats, weapon = weapon, known = known, changes = changes }
end

-- What every stat with this drive adds up to, or `default` when the book
-- has none. `named` picks one bar or damage type.
function Rules.driven(B, sheet, drive, default, named)
	local total = nil
	for _, stat in ipairs(B.stats) do
		if stat.drives == drive and (not named or stat.bar == named or stat.against == named) then
			total = (total or 0) + sheet.stats[stat.id]
		end
	end
	return total or default
end

local ABOUT_HURT = { max_health = true, health_regen = true, damage = true, defence = true, leech = true, resist = true }

-- Whether a book has stats but none about getting hurt, such as a farming
-- game's, whose heroes need no health.
function Rules.peaceful(B)
	for _, stat in ipairs(B.stats) do
		if ABOUT_HURT[stat.drives] then
			return false
		end
	end
	return #B.stats > 0
end

-- The bars the book's stats drive, in order, each once.
function Rules.bars(B)
	local bars = {}
	for _, stat in ipairs(B.stats) do
		if (stat.drives == "max_bar" or stat.drives == "bar_regen") and stat.bar ~= "" and not table.find(bars, stat.bar) then
			table.insert(bars, stat.bar)
		end
	end
	return bars
end

-- The lasting effects the book names, each with its number on the HUD: the
-- buffs first, then what abilities leave on whoever they strike.
function Rules.effects(B)
	local effects, has = {}, {}
	local function add(id, name, ability)
		if id ~= "" and not has[id] then
			has[id] = true
			table.insert(effects, { id = id, n = #effects + 1, name = name, ability = ability })
		end
	end
	for _, buff in ipairs(B.buffs) do
		add(buff.id, if buff.name ~= "" then buff.name else Rules.plain_name(buff.id))
	end
	for _, ability in ipairs(B.abilities) do
		add(ability.effect, Rules.plain_name(ability.effect), ability.id)
	end
	return effects
end

-- What `defence` leaves of a hit, in percent: 100 halves it, 300 quarters
-- it, and it never reaches nothing. Below 0 a hit lands harder, up to
-- double.
function Rules.left_of_hit(defence)
	return if defence >= 0 then 100 * 100 / (100 + defence) else 200 - 100 * 100 / (100 - defence)
end

local function changed(sheet, ability, field, value)
	local change = sheet.changes[ability.id] and sheet.changes[ability.id][field]
	if change then
		value = (value + change[1]) * (1 + change[2] / 100)
	end
	return math.max(0, value)
end

-- An ability's numbers for one hero: its skills' changes, their stats and
-- their haste worked in.
function Rules.ability(B, sheet, id)
	local ability = B.by.abilities[id]
	if not ability then
		return nil
	end
	local function of(field)
		return changed(sheet, ability, field, ability[field])
	end
	local bars = Rules.bars(B)
	return {
		entry = ability,
		amount = changed(sheet, ability, "amount", Rules.work_out(ability.steps, sheet.stats)),
		cost = of("cost"),
		bar = if ability.bar ~= "" then ability.bar else bars[1],
		cooldown = of("cooldown") * 100 / (100 + math.max(0, Rules.driven(B, sheet, "haste", 0))),
		cast = of("cast"),
		reach = of("reach"),
		radius = of("radius"),
		shots = math.clamp(math.floor(of("shots")), 1, 24),
		pierces = math.floor(of("pierces")),
		jumps = math.min(30, math.floor(of("jumps"))),
		lasts = of("lasts"),
		push = if ability.push < 0 then ability.push else of("push"),
		crit_chance = Rules.driven(B, sheet, "crit_chance", 0),
		crit_damage = Rules.driven(B, sheet, "crit_damage", 50),
	}
end

------------------------------------------------------------ learning skills

-- The points a hero has spent on each tree, and in all.
function Rules.spent(B, ranks)
	local trees, all = {}, 0
	for id, rank in pairs(ranks) do
		local skill = B.by.skills[id]
		if skill then
			local points = skill.cost * math.min(rank, skill.ranks)
			trees[skill.tree] = (trees[skill.tree] or 0) + points
			all += points
		end
	end
	return trees, all
end

-- Whether a hero with `points` may learn a skill's next rank, or why not,
-- in words for its tooltip.
function Rules.can_learn(B, hero, points, id)
	local skill = B.by.skills[id]
	if not skill then
		return false, "There is no such skill"
	end
	local class = B.by.classes[hero.class or ""]
	if class and #class.trees > 0 and not table.find(class.trees, skill.tree) then
		return false, `Not for a {class.name}`
	end
	local ranks = hero.ranks or {}
	if (ranks[id] or 0) >= skill.ranks then
		return false, "Learnt"
	end
	if hero.level < skill.needs_level then
		return false, `Needs level {skill.needs_level}`
	end
	for _, need in ipairs(skill.needs) do
		if (ranks[need] or 0) < 1 then
			return false, `Needs {B.by.skills[need].name}`
		end
	end
	local trees = Rules.spent(B, ranks)
	if (trees[skill.tree] or 0) < skill.needs_points then
		return false, `Needs {skill.needs_points} points in {B.by.trees[skill.tree].name}`
	end
	if points < skill.cost then
		return false, if skill.cost == 1 then "Needs a skill point" else `Needs {skill.cost} skill points`
	end
	return true
end

-------------------------------------------------- numbers a save holds

-- A hero's ranks as 8 numbers, 15 skills to each by the skills' own `n`,
-- one digit a skill, so a save, a screen and the network carry them small.
function Rules.pack_ranks(B, ranks)
	local packed = table.create(8, 0)
	for id, rank in pairs(ranks) do
		local skill = B.by.skills[id]
		if skill and rank > 0 then
			local at = skill.n - 1
			local word = at // 15 + 1
			packed[word] += math.min(rank, 9) * 10 ^ (at % 15)
		end
	end
	return packed
end

function Rules.read_ranks(B, packed)
	local ranks = {}
	for _, skill in ipairs(B.skills) do
		local at = skill.n - 1
		local rank = (packed[at // 15 + 1] or 0) // 10 ^ (at % 15) % 10
		if rank > 0 then
			ranks[skill.id] = math.min(rank, skill.ranks)
		end
	end
	return ranks
end

-- Points raised in each stat as 4 numbers, 5 stats to each by their `n`,
-- three digits a stat.
function Rules.pack_raised(B, raised)
	local packed = table.create(4, 0)
	for id, points in pairs(raised) do
		local stat = B.by.stats[id]
		if stat and points > 0 then
			local at = stat.n - 1
			packed[at // 5 + 1] += math.min(points, 999) * 1000 ^ (at % 5)
		end
	end
	return packed
end

function Rules.read_raised(B, packed)
	local raised = {}
	for _, stat in ipairs(B.stats) do
		local at = stat.n - 1
		local points = (packed[at // 5 + 1] or 0) // 1000 ^ (at % 5) % 1000
		if points > 0 then
			raised[stat.id] = points
		end
	end
	return raised
end

-------------------------------------------------------------------- loot

-- Picks one of `rows` by weight; `random()` answers from 0 up to 1. Nil
-- when every weight is 0.
local function pick(rows, weigh, random)
	local total = 0
	for _, row in ipairs(rows) do
		total += weigh(row)
	end
	if total <= 0 then
		return nil
	end
	local at = random() * total
	for _, row in ipairs(rows) do
		at -= weigh(row)
		if at < 0 then
			return row
		end
	end
	return rows[#rows]
end

-- The most things one roll of a loot table finds, and the most picks it
-- makes to find them, however many tables roll one another.
local MOST_FOUND, MOST_PICKS = 64, 400

-- What a loot table drops: a list of `{ item, count, rarity }`. `level` is
-- the level of what held it, `luck` its finder's, in percent.
function Rules.roll_table(B, id, level, luck, random)
	local found, picks = {}, 0
	local nothing = {}
	local function more()
		picks += 1
		return picks <= MOST_PICKS and #found < MOST_FOUND
	end
	local function roll(loot, depth)
		local function take(row)
			if row.table then
				if depth < 6 then
					roll(B.by.loot[row.table], depth + 1)
				end
			else
				local most = math.max(row.from, row.to)
				local count = row.from + math.min(most - row.from, math.floor(random() * (most - row.from + 1)))
				-- Each piece of gear has numbers of its own.
				local item = B.by.items[row.item]
				local each = if item and item.gear then 1 else count
				for _ = 1, math.min(count // each, MOST_FOUND - #found) do
					table.insert(found, { item = row.item, count = each, rarity = row.rarity })
				end
			end
		end
		for _, row in ipairs(loot.always) do
			if level >= row.needs_level then
				if not more() then
					return
				end
				take(row)
			end
		end
		local rows = {}
		for _, row in ipairs(loot.drops) do
			if level >= row.needs_level then
				table.insert(rows, row)
			end
		end
		table.insert(rows, nothing)
		for _ = 1, loot.rolls do
			if not more() then
				return
			end
			local row = pick(rows, function(row)
				return if row == nothing then loot.nothing * 100 / (100 + math.max(0, luck)) else row.weight
			end, random)
			if row and row ~= nothing then
				take(row)
			end
		end
	end
	local loot = B.by.loot[id]
	if loot then
		roll(loot, 1)
	end
	return found
end

-- Rolls one piece of gear's own numbers: its rarity, level, damage and
-- affixes. `least` is the lowest rarity it may have, by id.
function Rules.roll_gear(B, id, level, luck, least, random)
	local item = B.by.items[id]
	local numbers = { rarity = 0, level = math.max(1, math.floor(level)), damage = 0 }
	if not item or #B.rarities == 0 then
		return numbers
	end
	local from = 1
	for i, rarity in ipairs(B.rarities) do
		if rarity.id == least then
			from = i
		end
	end
	local rarity = B.by.rarities[item.rarity or ""]
	if not rarity then
		local rows = {}
		for i = from, #B.rarities do
			table.insert(rows, i)
		end
		-- Luck lifts the finer ones, each step up by as much again.
		local lift = 1 + math.max(0, luck) / 100
		local at = pick(rows, function(i)
			return B.rarities[i].weight * lift ^ (i - from)
		end, random)
		rarity = B.rarities[at or from]
	end
	numbers.rarity = rarity.n
	local damage = item.damage + item.damage_each_level * (numbers.level - 1)
	numbers.damage = math.floor(damage * rarity.power * (0.9 + 0.2 * random()) + 0.5)
	local taken = {}
	for i = 1, rarity.affixes do
		local rows = {}
		for _, affix in ipairs(B.affixes) do
			local fits = #affix.on == 0 or table.find(affix.on, item.kind)
			if fits and affix.stat and not taken[affix.id] and numbers.level >= affix.needs_level then
				table.insert(rows, affix)
			end
		end
		local affix = pick(rows, function(row)
			return row.weight
		end, random)
		if not affix then
			break
		end
		taken[affix.id] = true
		numbers["affix_" .. i] = affix.n * 1000 + math.min(999, math.floor(random() * 1000))
	end
	return numbers
end

-- A number as screens write it: no more than one decimal, and a comma for
-- thousands.
function Rules.written(n)
	n = math.floor(math.abs(n) * 10 + 0.5) / 10 * math.sign(n)
	local whole = tostring(math.floor(math.abs(n)))
	local parts = {}
	while #whole > 3 do
		table.insert(parts, 1, string.sub(whole, -3))
		whole = string.sub(whole, 1, -4)
	end
	table.insert(parts, 1, whole)
	local text = table.concat(parts, ",")
	local tenth = math.floor(math.abs(n) * 10 + 0.5) % 10
	return `{if n < 0 then "−" else ""}{text}{if tenth > 0 then `.{tenth}` else ""}`
end

local function signed(n, percent)
	return `{if n < 0 then "" else "+"}{Rules.written(n)}{if percent then "%" else ""}`
end

-- What players read for a number of an ability a skill or an item changes, and
-- what they read for one of it.
local CALLED = {
	cast = "wind-up", radius = "width", amount = "strength", pierces = "foes gone through", lasts = "duration",
}
local ONE = { shots = "shot", pierces = "foe gone through", jumps = "jump" }

local function called(change, n)
	return if n == 1 and ONE[change] then ONE[change] else CALLED[change] or change
end

-- What a list of gives says, a line each, `times` over.
function Rules.gives_lines(B, gives, times)
	local lines = {}
	for _, give in ipairs(gives) do
		if give.stat then
			local stat = B.by.stats[give.stat]
			if give.add ~= 0 then
				table.insert(lines, `{signed(give.add * times, stat.shown == "percent")} {stat.name}`)
			end
			if give.percent ~= 0 then
				table.insert(lines, `{signed(give.percent * times, true)} {stat.name}{if stat.shown == "percent" then " in all" else ""}`)
			end
		end
		if give.ability then
			local ability = B.by.abilities[give.ability]
			if give.change == "" then
				table.insert(lines, `Teaches {ability.name}`)
			else
				if give.add ~= 0 then
					table.insert(lines, `{ability.name}: {signed(give.add * times)} {called(give.change, give.add * times)}`)
				end
				if give.percent ~= 0 then
					table.insert(lines, `{ability.name}: {signed(give.percent * times, true)} {called(give.change)}`)
				end
			end
		end
	end
	return lines
end

-- A piece of gear's name with its affixes' words: "Mighty Iron sword of
-- Flame". Only the first of each side is said.
function Rules.gear_name(B, id, numbers, name)
	local item = B.by.items[id]
	local words = if item and item.name ~= Rules.plain_name(id) then item.name else name or (item and item.name) or Rules.plain_name(id)
	local before, after
	for _, one in ipairs(Rules.affixes_of(B, numbers)) do
		if one.affix.goes == "before" then
			before = before or one.affix.name
		else
			after = after or one.affix.name
		end
	end
	return `{if before then before .. " " else ""}{words}{if after then " " .. after else ""}`
end

-- What a piece of gear says about itself, a line each.
function Rules.gear_lines(B, id, numbers)
	local item = B.by.items[id]
	local lines = {}
	if not item then
		return lines
	end
	if (numbers.damage or 0) > 0 then
		table.insert(lines, `{Rules.written(numbers.damage)} damage`)
	end
	for _, line in ipairs(Rules.gives_lines(B, item.gives, gear_power(B, item, numbers))) do
		table.insert(lines, line)
	end
	for _, one in ipairs(Rules.affixes_of(B, numbers)) do
		local stat = B.by.stats[one.affix.stat]
		table.insert(lines, `{signed(one.value, one.affix.percent or stat.shown == "percent")} {stat.name}`)
	end
	return lines
end

-- What a piece of gear is worth.
function Rules.price(B, id, numbers)
	local item = B.by.items[id]
	if not item then
		return 0
	end
	return math.floor(item.price * gear_power(B, item, numbers) + 0.5)
end

return Rules
