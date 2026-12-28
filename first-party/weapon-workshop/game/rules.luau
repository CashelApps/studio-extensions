-- The weapon workshop's rules: what a kit may hold, which parts go on
-- which weapon, what a build shoots like, and the codes players share.
--
-- This file knows no engine. It takes plain tables and gives plain tables
-- back, uses only + - * /, floor, min, max and sqrt, and calls nothing of
-- any game or editor, so the same rules can be written again for another
-- engine and held to `format/vectors.json`. Everything that touches a game
-- is in the parts beside it. `docs/format.md` says what a kit holds.

local Rules = {
	--- The kit format this file reads.
	FORMAT = 1,
	--- The most slots one weapon has, counting those its parts add.
	MOST_SLOTS = 8,
	--- The largest number a weapon, part or finish may have.
	MOST_NUMBER = 1023,
	--- The most of each list a kit holds.
	MOST = { weapons = 64, slots = 32, parts = 512, finishes = 64, builds = 128 },
	--- The target weapons are tried at, in metres: how wide and tall its board
	--- is, and how far up it they are aimed. There is more room above than
	--- below, as a kick throws the aim up.
	BOARD = { wide = 1, tall = 1.25, aim = 0.4 },
}

local floor, min, max, sqrt = math.floor, math.min, math.max, math.sqrt

--------------------------------------------------------------------------------
-- What a weapon is made of: its stats
--------------------------------------------------------------------------------

-- `better` is 1 when more is better, -1 when less is, 0 when it is taste.
-- `group` sorts them for a person to read. `short` is the name on a chip.
local STATS = {
	{ id = "damage", name = "Damage", unit = "", min = 0, max = 9999, step = 1, default = 20, better = 1, group = "Power",
		about = "Health each shot or pellet takes." },
	{ id = "pellets", name = "Pellets", unit = "", min = 1, max = 32, step = 1, default = 1, better = 1, group = "Power",
		about = "How many pellets one shot fires." },
	{ id = "blast", name = "Blast", unit = "m", min = 0, max = 50, step = 0.1, default = 0, better = 1, group = "Power",
		about = "How far round where it lands is hurt; 0 is no blast." },
	{ id = "pierce", name = "Pierce", unit = "", min = 0, max = 8, step = 1, default = 0, better = 1, group = "Power",
		about = "How many bodies a shot goes through." },
	{ id = "knockback", name = "Knockback", unit = "m/s", min = 0, max = 100, step = 0.1, default = 0, better = 1, group = "Power",
		about = "How hard a hit pushes." },

	{ id = "fire_rate", name = "Fire rate", unit = "/min", min = 1, max = 3000, step = 1, default = 600, better = 1, group = "Firing",
		about = "Shots a minute with the trigger held." },
	{ id = "fires", name = "Fires", kind = "choice", options = { "trigger", "burst", "charge" }, default = "trigger", better = 0,
		group = "Firing", about = "What one pull does: a shot, a burst, or a charge let go." },
	{ id = "automatic", name = "Automatic", kind = "bool", default = true, better = 0, group = "Firing",
		about = "Keeps firing while the trigger is held." },
	{ id = "burst_shots", name = "Burst", unit = "shots", min = 2, max = 32, step = 1, default = 3, better = 1, group = "Firing",
		about = "Shots in one burst." },
	{ id = "charge_time", name = "Charge time", unit = "s", min = 0.05, max = 60, step = 0.05, default = 1, better = -1, group = "Firing",
		about = "How long a full charge takes." },

	{ id = "range", name = "Range", unit = "m", min = 1, max = 5000, step = 1, default = 150, better = 1, group = "Reach",
		about = "How far a shot goes at all." },
	{ id = "full_damage_to", name = "Full-damage distance", unit = "m", min = 0, max = 5000, step = 1, default = 40, better = 1, group = "Reach",
		about = "How far a shot keeps all of its damage." },
	{ id = "fades_by", name = "Fade-out distance", unit = "m", min = 0, max = 5000, step = 1, default = 120, better = 1, group = "Reach",
		about = "Where its damage has fallen to its least." },
	{ id = "least_damage", name = "Far damage", unit = "%", min = 0, max = 100, step = 1, default = 60, better = 1, group = "Reach",
		about = "The share of its damage it keeps far away." },
	{ id = "shot_speed", name = "Shot speed", unit = "m/s", min = 1, max = 1000, step = 1, default = 60, better = 1, group = "Reach",
		about = "How fast a flying shot travels: a dart, a rocket, a bolt." },

	{ id = "spread_hip", name = "Hip spread", unit = "°", min = 0, max = 45, step = 0.05, default = 2.5, better = -1, group = "Accuracy",
		about = "How far shots stray from the hip." },
	{ id = "spread_aim", name = "Aimed spread", unit = "°", min = 0, max = 45, step = 0.05, default = 0.4, better = -1, group = "Accuracy",
		about = "How far shots stray when aiming." },
	{ id = "spread_move", name = "Moving spread", unit = "°", min = 0, max = 10, step = 0.05, default = 0.3, better = -1, group = "Accuracy",
		about = "Spread added for each metre a second of walking." },
	{ id = "spread_grow", name = "Spread growth", unit = "°", min = 0, max = 45, step = 0.05, default = 0.15, better = -1, group = "Accuracy",
		about = "Spread each shot of a spray adds." },
	{ id = "spread_most", name = "Most growth", unit = "°", min = 0, max = 45, step = 0.1, default = 3, better = -1, group = "Accuracy",
		about = "The most a spray adds." },
	{ id = "spread_settle", name = "Spread settling", unit = "°/s", min = 0, max = 720, step = 0.5, default = 10, better = 1, group = "Accuracy",
		about = "How fast that settles again." },

	{ id = "kick_up", name = "Kick", unit = "°", min = 0, max = 30, step = 0.05, default = 0.6, better = -1, group = "Recoil",
		about = "How far each shot throws the aim up." },
	{ id = "kick_side", name = "Side kick", unit = "°", min = 0, max = 30, step = 0.05, default = 0.2, better = -1, group = "Recoil",
		about = "How far each shot throws the aim sideways." },
	{ id = "kick_run", name = "Side run", unit = "shots", min = 1, max = 32, step = 1, default = 4, better = 0, group = "Recoil",
		about = "Shots that kick one way before it swings to the other." },
	{ id = "kick_settle", name = "Kick settling", unit = "°/s", min = 0, max = 720, step = 0.5, default = 5, better = 1, group = "Recoil",
		about = "How fast the aim comes back down." },

	{ id = "aim_time", name = "Aim time", unit = "s", min = 0, max = 5, step = 0.01, default = 0.25, better = -1, group = "Handling",
		about = "How long bringing the sights up takes." },
	{ id = "zoom", name = "Zoom", unit = "x", min = 1, max = 20, step = 0.05, default = 1.25, better = 0, group = "Handling",
		about = "How much closer aiming brings the view." },
	{ id = "sway", name = "Sway", unit = "°", min = 0, max = 10, step = 0.05, default = 0.3, better = -1, group = "Handling",
		about = "How far the aim drifts while aiming." },
	{ id = "move_speed", name = "Walking speed", unit = "%", min = 10, max = 200, step = 1, default = 100, better = 1, group = "Handling",
		about = "Walking speed with it in hand, as a share of the usual." },
	{ id = "aim_move_speed", name = "Aimed walking", unit = "%", min = 10, max = 200, step = 1, default = 60, better = 1, group = "Handling",
		about = "Walking speed while aiming." },

	{ id = "magazine", name = "Magazine", unit = "", min = 0, max = 9999, step = 1, default = 30, better = 1, group = "Ammunition",
		about = "Rounds it holds; 0 needs none." },
	{ id = "spare", name = "Spare rounds", unit = "", min = 0, max = 99999, step = 1, default = 120, better = 1, group = "Ammunition",
		about = "Rounds carried to reload from." },
	{ id = "reload_time", name = "Reload", unit = "s", min = 0, max = 60, step = 0.05, default = 1.8, better = -1, group = "Ammunition",
		about = "How long a reload takes." },

	{ id = "loudness", name = "Loudness", unit = "m", min = 0, max = 2000, step = 1, default = 200, better = -1, group = "Stealth",
		about = "How far a shot is heard." },
}

local STAT = {}
for _, stat in STATS do
	stat.kind = stat.kind or "number"
	STAT[stat.id] = stat
end
Rules.STATS = STATS
Rules.STAT = STAT

-- The bars a player reads at a glance, 0 to 100. Each is a mix of stats or
-- of the numbers `Rules.figures` works out. `worst` and `best` are the ends
-- of the bar, and `root` bends it so small numbers can be told apart too. The
-- bench shows a `quiet` one only while a part would change it. A kit may give
-- its own list in `ratings`.
local RATINGS = {
	{ id = "damage", name = "Damage", of = { { of = "hit_share", worst = 0, best = 1, root = true } } },
	{ id = "fire_rate", name = "Fire rate", quiet = true, of = { { of = "fire_rate", worst = 0, best = 1200, root = true } } },
	{ id = "range", name = "Range", of = { { of = "reach", worst = 0, best = 400, root = true } } },
	{ id = "accuracy", name = "Accuracy", of = {
		{ of = "spread_aim", worst = 5, best = 0, weight = 3 },
		{ of = "spread_hip", worst = 9, best = 0, weight = 2 },
		{ of = "spread_move", worst = 2, best = 0, weight = 1 },
	} },
	{ id = "control", name = "Control", of = {
		{ of = "climb", worst = 8, best = 0, weight = 3 },
		{ of = "kick_side", worst = 2, best = 0, weight = 1 },
		{ of = "sway", worst = 2, best = 0, weight = 1 },
	} },
	{ id = "handling", name = "Handling", of = {
		{ of = "aim_time", worst = 0.8, best = 0.05, weight = 3 },
		{ of = "reload_time", worst = 5, best = 0.3, weight = 2 },
	} },
	{ id = "mobility", name = "Mobility", quiet = true, of = {
		{ of = "move_speed", worst = 60, best = 110, weight = 2 },
		{ of = "aim_move_speed", worst = 20, best = 100, weight = 1 },
	} },
	{ id = "capacity", name = "Capacity", quiet = true, of = { { of = "capacity", worst = 0, best = 100, root = true } } },
	{ id = "stealth", name = "Stealth", quiet = true, of = { { of = "loudness", worst = 400, best = 0 } } },
}
Rules.RATINGS = RATINGS

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------

local function has(list, value)
	if type(list) == "table" then
		for _, entry in list do
			if entry == value then
				return true
			end
		end
	end
	return false
end

local function clamp(value, low, high)
	return max(low, min(high, value))
end

-- Rounded to the nearest step, so 0.1 + 0.2 reads as 0.3 everywhere.
local function stepped(value, step)
	local whole = floor(value / step + 0.5)
	-- Steps under one are kept as a whole number divided, which is exact
	-- where multiplying by 0.05 is not.
	if step < 1 then
		return whole / floor(1 / step + 0.5)
	end
	return whole * step
end

-- A number as people write it: no trailing zeros, at most two decimals.
local function plain(value)
	local sign = if value < 0 then "-" else ""
	local hundredths = floor(math.abs(value) * 100 + 0.5)
	local whole = floor(hundredths / 100)
	local rest = hundredths - whole * 100
	if hundredths == 0 then
		sign = ""
	end
	local text = string.format("%d", whole)
	if rest > 0 then
		text ..= string.gsub(string.format(".%02d", rest), "0$", "")
	end
	return sign .. text
end
Rules.plain = plain

--- `value` of the stat `id` in words, such as `0.25 s` or `4x`.
function Rules.say(id, value)
	local stat = STAT[id]
	if type(value) == "boolean" then
		return if value then "yes" else "no"
	elseif type(value) ~= "number" then
		return tostring(value)
	end
	local unit = stat and stat.unit or ""
	if unit == "" then
		return plain(value)
	elseif unit == "x" or unit == "°" or unit == "%" or unit == "°/s" then
		return plain(value) .. unit
	end
	return plain(value) .. " " .. unit
end

-- How many single letters apart two words are, for "did you mean".
local function apart(a, b)
	local row = {}
	for j = 0, #b do
		row[j] = j
	end
	for i = 1, #a do
		local before = row[0]
		row[0] = i
		for j = 1, #b do
			local was = row[j]
			local cost = if string.byte(a, i) == string.byte(b, j) then 0 else 1
			row[j] = min(row[j] + 1, row[j - 1] + 1, before + cost)
			before = was
		end
	end
	return row[#b]
end

--- The name in `names` nearest to `word`, or nil when none is near.
function Rules.nearest(word, names)
	local best, least = nil, 4
	for _, name in names do
		local d = apart(string.lower(tostring(word)), string.lower(name))
		if string.find(name, tostring(word), 1, true) then
			d = min(d, 2)
		end
		if d < least then
			best, least = name, d
		end
	end
	return best
end

local function stat_ids()
	local out = {}
	for _, stat in STATS do
		table.insert(out, stat.id)
	end
	return out
end

--------------------------------------------------------------------------------
-- What a part changes
--------------------------------------------------------------------------------

--- Reads one change, as a part's `changes` writes it, for the stat `id`.
--- `"+5"` and `"-0.5"` add, `"+20%"` and `"-10%"` take a share, `"x2"`
--- multiplies and `"=4"` sets. A stat that isn't a number is set, as
--- `true`, `false` or a word. Gives `{ how, by }`, or nil and what is wrong.
function Rules.read_change(id, change)
	local stat = STAT[id]
	if not stat then
		local near = Rules.nearest(id, stat_ids())
		return nil, `there is no stat called {tostring(id)}` .. (if near then `; did you mean {near}?` else "")
	end
	if stat.kind == "bool" then
		if type(change) == "boolean" then
			return { how = "set", by = change }
		elseif change == "=true" or change == "true" then
			return { how = "set", by = true }
		elseif change == "=false" or change == "false" then
			return { how = "set", by = false }
		end
		return nil, `{id} is yes or no: write true or false`
	elseif stat.kind == "choice" then
		local word = if type(change) == "string" then string.gsub(change, "^=", "") else nil
		if word and has(stat.options, word) then
			return { how = "set", by = word }
		end
		return nil, `{id} is one of {table.concat(stat.options, ", ")}`
	end
	if type(change) ~= "string" then
		return nil, `write {id}'s change as text: "+5" adds, "-10%" takes a share off, "x2" doubles and "=4" sets`
	end
	local text = string.gsub(change, "%s+", "")
	local sign, digits, share = string.match(text, "^([%+%-])(%d*%.?%d+)(%%?)$")
	if sign then
		local by = tonumber(digits)
		if by then
			by = if sign == "-" then -by else by
			if share == "%" then
				if by < -100 then
					return nil, `{id} can't lose more than all of itself: -100% is the most`
				end
				return { how = "times", by = 1 + by / 100 }
			end
			return { how = "add", by = by }
		end
	end
	local times = string.match(text, "^[x%*](%d*%.?%d+)$")
	if times and tonumber(times) then
		return { how = "times", by = tonumber(times) }
	end
	local set = string.match(text, "^=(%-?%d*%.?%d+)$")
	if set and tonumber(set) then
		return { how = "set", by = tonumber(set) }
	end
	return nil, `"{change}" isn't a change: "+5" adds, "-10%" takes a share off, "x2" doubles and "=4" sets`
end

--- Whether a change to the stat `id` helps (1), costs (-1) or is a matter
--- of taste (0).
function Rules.helps(id, read)
	local stat = STAT[id]
	if not stat or not read or stat.better == 0 or type(read.by) ~= "number" then
		return 0
	end
	local way
	if read.how == "add" then
		way = read.by
	elseif read.how == "times" then
		way = read.by - 1
	else
		return 0
	end
	if way == 0 then
		return 0
	end
	return if (way > 0) == (stat.better > 0) then 1 else -1
end

--- A part's changes as short chips to read, the good first:
--- `{ stat, text, helps }` each, such as `-20% Kick`. With `base`, a
--- weapon's own stats, a change that sets a stat says whether it helps too.
function Rules.chips(part, base)
	local good, taste, bad = {}, {}, {}
	for _, stat in STATS do
		local change = part.changes and part.changes[stat.id]
		if change ~= nil then
			local read = Rules.read_change(stat.id, change)
			if read then
				local text
				if stat.kind == "bool" then
					text = if read.by then stat.name else `Not {string.lower(stat.name)}`
				elseif stat.kind == "choice" then
					text = `{stat.name}: {read.by}`
				elseif read.how == "set" then
					text = `{Rules.say(stat.id, read.by)} {stat.name}`
				elseif read.how == "add" then
					text = `{if read.by >= 0 then "+" else ""}{Rules.say(stat.id, read.by)} {stat.name}`
				else
					local share = (read.by - 1) * 100
					text = `{if share >= 0 then "+" else ""}{plain(share)}% {stat.name}`
				end
				local helps = Rules.helps(stat.id, read)
				local was = base and base[stat.id]
				if read.how == "set" and stat.kind == "number" and was and was ~= read.by and stat.better ~= 0 then
					helps = if (read.by > was) == (stat.better > 0) then 1 else -1
				end
				table.insert(if helps > 0 then good elseif helps < 0 then bad else taste,
					{ stat = stat.id, text = text, helps = helps })
			end
		end
	end
	for _, chip in taste do
		table.insert(good, chip)
	end
	for _, chip in bad do
		table.insert(good, chip)
	end
	return good
end

--------------------------------------------------------------------------------
-- Opening a kit
--------------------------------------------------------------------------------

local function by_id(list)
	local ids, numbers = {}, {}
	for _, entry in list or {} do
		if type(entry) == "table" then
			if entry.id ~= nil and ids[entry.id] == nil then
				ids[entry.id] = entry
			end
			if entry.number ~= nil and numbers[entry.number] == nil then
				numbers[entry.number] = entry
			end
		end
	end
	return ids, numbers
end

local NONE = {}

-- A list a kit gives, or none for one left out or written wrong.
local function listed(list)
	return if type(list) == "table" then list else NONE
end

--- Whether a part adds, needs or blocks others. One that doesn't never
--- takes another off or waits for one, so most builds take the short way.
function Rules.tied(part)
	return #listed(part.adds) > 0 or #listed(part.needs) > 0 or #listed(part.blocks) > 0
end
local tied = Rules.tied

--- Opens a kit for the calls below: the kit with its lists indexed, and
--- what never changes about it worked out once, since a game asks at every
--- press. It never changes the kit, and a kit with mistakes still opens, so
--- a tool can show what is wrong with `Rules.check`. Open it again after
--- changing it.
function Rules.open(kit)
	local book = {
		kit = kit,
		weapons = kit.weapons or {},
		slots = kit.slots or {},
		parts = kit.parts or {},
		finishes = kit.finishes or {},
		builds = kit.builds or {},
		ratings = kit.ratings or RATINGS,
		health = kit.health or 100,
	}
	book.weapon, book.weapon_numbered = by_id(book.weapons)
	book.slot = by_id(book.slots)
	book.part, book.part_numbered = by_id(book.parts)
	book.finish, book.finish_numbered = by_id(book.finishes)
	book.build = by_id(book.builds)
	-- By slot: the parts that go there, in the kit's order.
	book.parts_in = {}
	-- The parts that bring slots of their own, and the slots that can hang on
	-- a part rather than on the weapon.
	book.adders, book.carried = {}, {}
	for _, part in book.parts do
		if type(part) == "table" and type(part.mounts) == "table" then
			for slot in part.mounts do
				book.carried[slot] = true
			end
		end
		if type(part) == "table" and part.slot ~= nil then
			local list = book.parts_in[part.slot]
			if not list then
				list = {}
				book.parts_in[part.slot] = list
			end
			table.insert(list, part)
			if #listed(part.adds) > 0 then
				table.insert(book.adders, part)
			end
		end
	end
	-- By the weapon or part itself, so another of the same id is never
	-- taken for it.
	book.every, book.bases, book.reads = {}, {}, {}
	for _, weapon in book.weapons do
		if type(weapon) == "table" then
			book.every[weapon] = Rules.every_slot(book, weapon)
			book.bases[weapon] = Rules.base(weapon)
		end
	end
	for _, part in book.parts do
		if type(part) == "table" and type(part.changes) == "table" then
			local list = {}
			for id, change in part.changes do
				local read = Rules.read_change(id, change)
				if read then
					table.insert(list, { id = id, how = read.how, by = read.by })
				end
			end
			book.reads[part] = list
		end
	end
	-- Each ready-made build as it goes on its weapon, and its parts.
	book.ready = {}
	for _, entry in book.builds do
		if type(entry) == "table" and book.weapon[entry.weapon] then
			local made = Rules.settle(book, {
				weapon = entry.weapon,
				parts = listed(entry.parts),
				finish = entry.finish or book.weapon[entry.weapon].finish,
			})
			book.ready[entry] = { build = made, fitted = Rules.fitted(book, made) }
		end
	end
	return book
end

-- What a `fits`, `needs` or `blocks` word means for a weapon: its id, its
-- class or one of its tags.
local function weapon_is(weapon, word)
	return weapon.id == word or weapon.class == word or has(weapon.tags, word)
end

local function part_is(part, word)
	return part.id == word or has(part.tags, word)
end

--- Whether a part is made for a weapon at all, whatever else is on it.
function Rules.made_for(weapon, part)
	local fits = listed(part.fits)
	if #fits == 0 then
		return true
	end
	for _, word in fits do
		if weapon_is(weapon, word) then
			return true
		end
	end
	return false
end

--- Every slot a weapon can ever have, in the order its state keeps them:
--- its own, then those its parts add, then those those parts add.
function Rules.every_slot(book, weapon)
	local known = book.every and book.every[weapon]
	if known then
		return known
	end
	local out, seen = {}, {}
	local function add(id)
		if not seen[id] and #out < Rules.MOST_SLOTS then
			seen[id] = true
			table.insert(out, id)
		end
	end
	for _, id in listed(weapon.slots) do
		add(id)
	end
	local at = 1
	while at <= #out do
		for _, part in book.adders do
			if part.slot == out[at] and Rules.made_for(weapon, part) then
				for _, id in part.adds do
					add(id)
				end
			end
		end
		at += 1
	end
	return out
end

-- Whether a part on the build brings slots of its own.
local function brings(book, build)
	if #book.adders > 0 then
		for _, id in build.parts or NONE do
			local part = book.part[id]
			if part and #listed(part.adds) > 0 then
				return true
			end
		end
	end
	return false
end

--- The slots a build has now, in order, each `{ id, slot, index, from }`:
--- `index` is its place in `Rules.every_slot` and `from` the part that adds
--- it, or nil for the weapon's own.
function Rules.open_slots(book, build)
	local weapon = book.weapon[build.weapon]
	if not weapon then
		return {}
	end
	local from = {}
	local open = {}
	for _, id in listed(weapon.slots) do
		open[id] = true
	end
	-- A part's slots are open only while the slot it sits in is.
	local every = Rules.every_slot(book, weapon)
	local more = true
	while more do
		more = false
		for _, id in every do
			local part = open[id] and build.parts and book.part[build.parts[id]]
			if part then
				for _, added in listed(part.adds) do
					if not open[added] and has(every, added) then
						open[added] = true
						from[added] = part.id
						more = true
					end
				end
			end
		end
	end
	local out = {}
	for index, id in every do
		if open[id] then
			table.insert(out, { id = id, slot = book.slot[id], index = index, from = from[id] })
		end
	end
	return out
end

--- The parts that can ever go in a slot of a weapon, in the kit's order.
function Rules.parts_for(book, weapon, slot)
	local out = {}
	for _, part in book.parts_in[slot] or {} do
		if Rules.made_for(weapon, part) then
			table.insert(out, part)
		end
	end
	return out
end

local function name_of(book, id)
	local thing = book.part[id] or book.slot[id] or book.weapon[id]
	return thing and thing.name or tostring(id)
end

-- The fitted parts of a build, by slot order, as `{ slot, part }`.
local function fitted(book, build)
	local out = {}
	if not brings(book, build) then
		-- Only the weapon's own slots are open, which come first.
		local weapon, parts = book.weapon[build.weapon], build.parts or NONE
		for index, slot in weapon and Rules.every_slot(book, weapon) or NONE do
			local part = book.part[parts[slot]]
			if part and index <= #listed(weapon.slots) then
				table.insert(out, { slot = slot, part = part })
			end
		end
		return out
	end
	for _, open in Rules.open_slots(book, build) do
		local part = build.parts and book.part[build.parts[open.id]]
		if part then
			table.insert(out, { slot = open.id, part = part })
		end
	end
	return out
end
Rules.fitted = fitted

--- Whether any part on a build adds, needs or blocks others. While none
--- does, a part no other is tied to goes on without touching the rest.
function Rules.tied_up(book, build)
	for _, id in build.parts or {} do
		local part = book.part[id]
		if part and tied(part) then
			return true
		end
	end
	return false
end

-- Why two parts can't be on together, or nil.
local function clash(one, other)
	for _, word in listed(one.blocks) do
		if part_is(other, word) or other.slot == word then
			return true
		end
	end
	for _, word in listed(other.blocks) do
		if part_is(one, word) or one.slot == word then
			return true
		end
	end
	return false
end

-- The first word of `needs` nothing on the build answers, or nil.
local function missing(book, build, part, without)
	local weapon = book.weapon[build.weapon]
	for _, word in listed(part.needs) do
		local met = weapon_is(weapon, word)
		for _, on in fitted(book, build) do
			if on.part ~= part and on.slot ~= without and part_is(on.part, word) then
				met = true
			end
		end
		if not met then
			return word
		end
	end
	return nil
end

--- A new, empty build of a weapon: its own parts (`starts`) and finish.
function Rules.start(book, weapon_id)
	local weapon = book.weapon[weapon_id]
	local build = { weapon = weapon_id, parts = {} }
	if weapon then
		for slot, part in weapon.starts or {} do
			build.parts[slot] = part
		end
		build.finish = weapon.finish
	end
	return (Rules.settle(book, build))
end

--- A ready-made build of the kit as it goes on its weapon: a build of its
--- own, to change as you like. Nil when the kit has no such weapon.
function Rules.ready(book, entry)
	local ready = book.ready[entry]
	if not ready then
		return nil
	end
	local made = ready.build
	return { weapon = made.weapon, parts = table.clone(made.parts), finish = made.finish }
end

--- Takes off a build whatever can't be on it: parts the kit no longer has,
--- parts whose slot has gone, parts that miss what they need. Gives a new
--- build and what came off, each `{ slot, part, why }`.
function Rules.settle(book, build)
	local weapon = book.weapon[build.weapon]
	local out = { weapon = build.weapon, parts = {}, finish = build.finish }
	local off = {}
	if not weapon then
		return out, off
	end
	if out.finish and not book.finish[out.finish] then
		out.finish = nil
	end
	local own, every = listed(weapon.slots), Rules.every_slot(book, weapon)
	local again = false
	for slot, id in build.parts or {} do
		local part = book.part[id]
		if not part then
			table.insert(off, { slot = slot, part = id, why = "it is no longer in the kit" })
		elseif part.slot ~= slot or not (has(own, slot) or has(every, slot)) or not Rules.made_for(weapon, part) then
			table.insert(off, { slot = slot, part = id, why = `it isn't made for the {weapon.name or weapon.id}` })
		else
			out.parts[slot] = id
			-- A part tied to others, or in a slot another part brings, may
			-- have to come off.
			again = again or tied(part) or not has(own, slot)
		end
	end
	-- Each round may free or close more, so go on until nothing comes off.
	while again do
		again = false
		local open = {}
		for _, entry in Rules.open_slots(book, out) do
			open[entry.id] = true
		end
		for _, slot in every do
			local id = out.parts[slot]
			local part = id and book.part[id]
			if part and not open[slot] then
				out.parts[slot] = nil
				table.insert(off, { slot = slot, part = id, why = "nothing holds it now" })
				again = true
			end
		end
		if not again then
			for _, on in fitted(book, out) do
				local word = missing(book, out, on.part)
				if word then
					out.parts[on.slot] = nil
					table.insert(off, { slot = on.slot, part = on.part.id, why = `it needs {name_of(book, word)}` })
					again = true
					break
				end
			end
		end
		if not again then
			-- Of two that clash, the one in the later slot comes off.
			local on = fitted(book, out)
			for i = 1, #on do
				for j = i + 1, #on do
					if not again and clash(on[i].part, on[j].part) then
						out.parts[on[j].slot] = nil
						table.insert(off, { slot = on[j].slot, part = on[j].part.id,
							why = `it can't go with {on[i].part.name}` })
						again = true
					end
				end
			end
		end
	end
	return out, off
end

--- Whether a part can go on a build, and why not. A part that would push
--- others off can go on: `Rules.fit` says which came off.
function Rules.can_fit(book, build, part_id)
	local part, weapon = book.part[part_id], book.weapon[build.weapon]
	if not weapon then
		return false, "that weapon isn't in the kit"
	elseif not part then
		return false, "that part isn't in the kit"
	elseif not Rules.made_for(weapon, part) then
		return false, `it isn't made for the {weapon.name or weapon.id}`
	end
	-- A weapon's own slots are always open.
	local open = has(listed(weapon.slots), part.slot)
	if not open then
		for _, entry in Rules.open_slots(book, build) do
			open = open or entry.id == part.slot
		end
	end
	if not open then
		return false, `there is no {name_of(book, part.slot)} to put it on`
	end
	local word = missing(book, build, part, part.slot)
	if word then
		return false, `it needs {name_of(book, word)} first`
	end
	return true, nil
end

--- Puts a part on a build, in place of what its slot held, and takes off
--- whatever can't stay with it. Gives a new build and what came off, or the
--- same build, nil and why when it can't go on.
function Rules.fit(book, build, part_id)
	local fine, why = Rules.can_fit(book, build, part_id)
	if not fine then
		return build, nil, why
	end
	local part = book.part[part_id]
	local out = { weapon = build.weapon, parts = {}, finish = build.finish }
	for slot, id in build.parts or {} do
		out.parts[slot] = id
	end
	out.parts[part.slot] = part_id
	local off = {}
	-- Only a part tied to others can clash with one.
	for _, on in if tied(part) or Rules.tied_up(book, build) then fitted(book, out) else {} do
		if on.part ~= part and clash(part, on.part) then
			out.parts[on.slot] = nil
			table.insert(off, { slot = on.slot, part = on.part.id, why = `it can't go with {part.name}` })
		end
	end
	local settled, more = Rules.settle(book, out)
	for _, entry in more do
		table.insert(off, entry)
	end
	if settled.parts[part.slot] ~= part_id then
		return build, nil, "it can't stay on with what it takes off"
	end
	return settled, off
end

--- Takes the part in a slot off, and whatever can't stay without it.
function Rules.clear(book, build, slot)
	local out = { weapon = build.weapon, parts = {}, finish = build.finish }
	for at, id in build.parts or {} do
		if at ~= slot then
			out.parts[at] = id
		end
	end
	return Rules.settle(book, out)
end

--------------------------------------------------------------------------------
-- What a build shoots like
--------------------------------------------------------------------------------

--- A weapon's own stats, with the usual value where it gives none.
function Rules.base(weapon)
	local out, stats = {}, listed(weapon and weapon.stats)
	for _, stat in STATS do
		local own = stats[stat.id]
		if stat.kind == "number" then
			out[stat.id] = stepped(clamp(if type(own) == "number" then own else stat.default, stat.min, stat.max), stat.step)
		elseif stat.kind == "bool" then
			out[stat.id] = if type(own) == "boolean" then own else stat.default
		else
			out[stat.id] = if has(stat.options, own) then own else stat.default
		end
	end
	return out
end

--- A build's stats. For each stat every `=` goes first (of several, the one
--- in the last slot counts), then every `+` and `-` is added, then every
--- share and `x` multiplies, and the end is held to the stat's range and
--- rounded to its step. So the order parts were put on never matters.
function Rules.stats(book, build)
	local weapon = book.weapon[build.weapon]
	local known = book.bases[weapon]
	local out = if known then table.clone(known) else Rules.base(weapon)
	local add, times, touched = {}, {}, {}
	for _, on in fitted(book, build) do
		for _, read in book.reads[on.part] or {} do
			local id = read.id
			touched[id] = true
			if read.how == "set" then
				out[id] = read.by
			elseif read.how == "add" then
				add[id] = (add[id] or 0) + read.by
			else
				times[id] = (times[id] or 1) * read.by
			end
		end
	end
	for id in touched do
		local stat = STAT[id]
		if stat.kind == "number" then
			local value = (out[id] + (add[id] or 0)) * (times[id] or 1)
			out[id] = stepped(clamp(value, stat.min, stat.max), stat.step)
		end
	end
	return out
end

--- The damage one hit does to a body `metres` away, before armour. Every
--- pellet is taken to land.
function Rules.damage_at(stats, metres)
	if metres > stats.range then
		return 0
	end
	local share = 1
	if stats.fades_by > stats.full_damage_to and metres > stats.full_damage_to then
		local along = min(1, (metres - stats.full_damage_to) / (stats.fades_by - stats.full_damage_to))
		share = 1 - along * (1 - stats.least_damage / 100)
	end
	return stats.damage * share * stats.pellets
end

--- The seconds from the first shot to the last of `shots`, by how it fires.
--- A burst weapon waits `burst_wait` seconds (0.3 when left out) between
--- bursts, and a charge weapon charges before each shot.
function Rules.firing_time(stats, shots, burst_wait)
	local every = 60 / stats.fire_rate
	if shots <= 0 then
		return 0
	elseif stats.fires == "charge" then
		return shots * stats.charge_time + (shots - 1) * every
	elseif stats.fires == "burst" then
		local bursts = floor((shots - 1) / stats.burst_shots)
		return (shots - 1) * every + bursts * (burst_wait or 0.3)
	end
	return (shots - 1) * every
end

--- Seconds to bring down a body with `health` left, `metres` away, with
--- every shot landing, counting reloads. Nil when it never does.
function Rules.kill_time(stats, health, metres)
	local hit = floor(Rules.damage_at(stats, metres or 0) + 0.5)
	if hit <= 0 then
		return nil, nil
	end
	local shots = math.ceil(health / hit)
	local time = Rules.firing_time(stats, shots)
	if stats.magazine > 0 then
		time += floor((shots - 1) / stats.magazine) * stats.reload_time
	end
	return time, shots
end

-- A disc of this radius, in metres, is as much of a target as a person.
local PERSON = 0.4

--- Seconds a fair fight takes `metres` away: the sights come up, the trigger
--- is held, and the player pulls most of the kick back down. The shots that
--- the spread and the rest of the kick send past somebody the size of a
--- person don't count. Nil when it takes over a minute, or never happens.
function Rules.fight_time(stats, health, metres)
	local hit = Rules.damage_at(stats, metres)
	if hit <= 0 then
		return nil
	end
	local every = 60 / stats.fire_rate
	local grown, left = 0, health
	-- A blast hurts from beside them too.
	local target = PERSON + 0.5 * stats.blast
	local spray = Rules.spray(stats, 24)
	for shot = 1, 600 do
		local kick = spray[min(shot, #spray)]
		-- A player steadies seven tenths of it.
		local off = 0.3 * sqrt(kick.x * kick.x + kick.y * kick.y) + 0.5 * stats.sway
		local cone = stats.spread_aim + grown
		local wide = math.tan(math.rad(sqrt(cone * cone + off * off))) * metres
		left -= hit * (if wide > target then (target / wide) ^ 2 else 1)
		if left <= 0.5 then
			local time = stats.aim_time + Rules.firing_time(stats, shot)
			if stats.magazine > 0 then
				time += floor((shot - 1) / stats.magazine) * stats.reload_time
			end
			return if time <= 60 then time else nil
		end
		grown = max(0, min(stats.spread_most, grown + stats.spread_grow) - stats.spread_settle * every)
	end
	return nil
end

--- Where the aim goes over `shots` shots of a held trigger nobody steadies:
--- a list of `{ x, y }` in degrees, right and up from where it began.
function Rules.spray(stats, shots)
	local out = {}
	local x, y = 0, 0
	local every = 60 / stats.fire_rate
	local back = stats.kick_settle * every
	for shot = 0, shots - 1 do
		table.insert(out, { x = x, y = y })
		y += stats.kick_up
		x += if floor(shot / stats.kick_run) % 2 == 0 then stats.kick_side else -stats.kick_side
		y = max(0, y - back)
		x = if x > 0 then max(0, x - back) else min(0, x + back)
	end
	return out
end

-- How far off to the side something `degrees` off is, a metre away. Past 89
-- it stays there, as it never comes down again.
local function off_to(degrees)
	local turn = max(-89, min(89, degrees)) * 0.017453292519943295
	local square = turn * turn
	return turn * (15 - square) / (15 - 6 * square)
end

--- Where `shots` shots of a held trigger nobody steadies land on a target
--- `metres` away: a list of `{ shot, x, y, on }` in metres right of and above
--- where it was aimed, one for each pellet, with `on` false for one that
--- misses `Rules.BOARD`. Where in its spread each goes is the same every time
--- and evenly shared out, so two builds side by side differ by what they are
--- and never by luck.
function Rules.marks(stats, metres, shots)
	local out = {}
	local board = Rules.BOARD
	local side, low, high = board.wide / 2 - 0.01, 0.01 - board.aim, board.tall - board.aim - 0.01
	local grown, every = 0, 60 / stats.fire_rate
	-- A direction that turns 137.5 degrees each time, and how far out.
	local across, up, far = 1, 0, 0.31
	for shot, aim in Rules.spray(stats, shots) do
		local spread = stats.spread_aim + grown
		for _ = 1, stats.pellets do
			across, up = across * -0.7373688781 - up * 0.6754902942, across * 0.6754902942 + up * -0.7373688781
			far += 0.6180339887
			far -= floor(far)
			local out_by = sqrt(far) * spread
			local x, y = off_to(aim.x + across * out_by) * metres, off_to(aim.y + up * out_by) * metres
			table.insert(out, { shot = shot, x = x, y = y, on = max(x, -x) < side and y > low and y < high })
		end
		grown = max(0, min(stats.spread_most, grown + stats.spread_grow) - stats.spread_settle * every)
	end
	return out
end

--- Numbers worked out from a build's stats, for ratings, charts and words.
function Rules.figures(stats, health)
	health = health or 100
	local hit = stats.damage * stats.pellets
	local spray = Rules.spray(stats, 10)
	local climb = 0
	for _, at in spray do
		climb = max(climb, at.y)
	end
	-- Where its damage has fallen to three quarters: how far it is any good.
	local reach = stats.range
	if stats.fades_by > stats.full_damage_to and stats.least_damage < 75 then
		local along = 0.25 / (1 - stats.least_damage / 100)
		reach = min(reach, stats.full_damage_to + along * (stats.fades_by - stats.full_damage_to))
	end
	local time, shots = Rules.kill_time(stats, health, 0)
	local cycle = Rules.firing_time(stats, max(1, stats.magazine)) + 60 / stats.fire_rate
	local second = if stats.magazine > 0
		then hit * stats.magazine / (cycle + stats.reload_time)
		else hit / (60 / stats.fire_rate)
	return {
		hit = hit,
		hit_share = hit / health,
		reach = reach,
		climb = climb,
		capacity = if stats.magazine == 0 then 100 else stats.magazine,
		kill_time = time,
		kill_shots = shots,
		damage_a_second = hit * stats.fire_rate / 60,
		kept_up = second,
	}
end

--- A build's bars, 0 to 100, in the kit's order: `{ id, name, value }`. All
--- of them, or those from the `first` to the `last` of the kit's.
function Rules.ratings(book, stats, first, last)
	local figures = Rules.figures(stats, book.health)
	local out = {}
	for at = first or 1, min(last or #book.ratings, #book.ratings) do
		local rating = book.ratings[at]
		local total, weights = 0, 0
		for _, row in rating.of do
			local value = figures[row.of]
			if value == nil then
				value = stats[row.of]
			end
			if type(value) == "number" and row.best ~= row.worst then
				local share = clamp((value - row.worst) / (row.best - row.worst), 0, 1)
				if row.root then
					share = sqrt(share)
				end
				total += share * (row.weight or 1)
				weights += row.weight or 1
			end
		end
		table.insert(out, {
			id = rating.id,
			name = rating.name,
			value = if weights > 0 then floor(total / weights * 100 + 0.5) else 0,
		})
	end
	return out
end

--- What changed between two builds' stats, in the stats' order: each
--- `{ stat, name, from, to, text, helps }`, with `helps` 1 for better.
function Rules.compare(before, after)
	local out = {}
	for _, stat in STATS do
		local from, to = before[stat.id], after[stat.id]
		if from ~= to and from ~= nil and to ~= nil then
			local helps = 0
			if stat.kind == "number" and stat.better ~= 0 then
				helps = if (to > from) == (stat.better > 0) then 1 else -1
			end
			table.insert(out, {
				stat = stat.id,
				name = stat.name,
				from = from,
				to = to,
				text = `{Rules.say(stat.id, from)} to {Rules.say(stat.id, to)}`,
				helps = helps,
			})
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- What a player may use
--------------------------------------------------------------------------------

--- What keeps a player from a part or a finish, or nil when it is theirs.
--- `holder` is `{ level, money, owned }`, with `owned` a table of the ids
--- they have, or a function that says whether they have one. Gives `{ why, text, price }`: `level` when their level is too
--- low, `price` when they must buy it, `find` when it must be found.
function Rules.lock(thing, holder)
	local unlock = thing and thing.unlock
	if not unlock then
		return nil
	end
	local owned = holder.owned
	if owned and (if type(owned) == "function" then owned(thing.id) else owned[thing.id]) then
		return nil
	end
	if unlock.level and (holder.level or 0) < unlock.level then
		return { why = "level", text = `Reach level {plain(unlock.level)}` }
	elseif unlock.price and unlock.price > 0 then
		return { why = "price", text = `Buy for {plain(unlock.price)}`, price = unlock.price }
	elseif unlock.find then
		return { why = "find", text = if type(unlock.find) == "string" then unlock.find else "Find it in the world" }
	end
	return nil
end

--- Takes off a build the parts and finish its player has no right to. Gives
--- a new build and what came off, each `{ slot, part, why }` or
--- `{ finish, why }`.
function Rules.only_owned(book, build, holder)
	local out = { weapon = build.weapon, parts = {}, finish = build.finish }
	local off = {}
	local weapon = book.weapon[build.weapon]
	for slot, id in build.parts or {} do
		local part = book.part[id]
		local lock = part and Rules.lock(part, holder)
		if lock and not (weapon and weapon.starts and weapon.starts[slot] == id) then
			table.insert(off, { slot = slot, part = id, why = lock.text })
		else
			out.parts[slot] = id
		end
	end
	local lock = out.finish and Rules.lock(book.finish[out.finish], holder)
	if lock and not (weapon and weapon.finish == out.finish) then
		table.insert(off, { finish = out.finish, why = lock.text })
		out.finish = weapon and weapon.finish
	end
	local settled, more = Rules.settle(book, out)
	for _, entry in more do
		table.insert(off, entry)
	end
	return settled, off
end

--------------------------------------------------------------------------------
-- A build as numbers, and as a code to share
--------------------------------------------------------------------------------

--- A build as whole numbers, for saves, state and codes:
--- `{ weapon, finish, slots = { ... } }`, each a thing's own number or 0,
--- with the slots in `Rules.every_slot`'s order.
function Rules.numbers(book, build)
	local weapon = book.weapon[build.weapon]
	local out = { weapon = weapon and weapon.number or 0, finish = 0, slots = {} }
	local finish = build.finish and book.finish[build.finish]
	out.finish = finish and finish.number or 0
	if weapon then
		for index, slot in Rules.every_slot(book, weapon) do
			local part = build.parts and book.part[build.parts[slot]]
			out.slots[index] = part and part.number or 0
		end
	end
	return out
end

-- The build a weapon's and a finish's number say, and those of parts, which
-- are `numbers` from `first` to `last`. A part goes in one slot only, so its
-- number says where it goes: a save still reads right when the kit has its
-- slots in another order now.
local function numbered(book, weapon, finish, numbers, first, last)
	local thing = book.weapon_numbered[weapon]
	if not thing then
		return nil
	end
	local parts, worn = {}, book.finish_numbered[finish]
	for at = first, last do
		local part = book.part_numbered[numbers[at] or 0]
		if part then
			parts[part.slot] = part.id
		end
	end
	return { weapon = thing.id, parts = parts, finish = worn and worn.id or nil }
end

--- The build those numbers say, settled, and what came off. Nil when the
--- kit has no such weapon.
function Rules.from_numbers(book, numbers)
	local build = numbered(book, numbers.weapon, numbers.finish, numbers.slots, 1, Rules.MOST_SLOTS)
	if not build then
		return nil, nil
	end
	return Rules.settle(book, build)
end

-- No I, L, O or U, so a code read aloud or off a picture comes out right.
local LETTERS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
-- What each letter is worth, by its byte.
local WORTH = {}
for at = 1, #LETTERS do
	WORTH[string.byte(LETTERS, at)] = at - 1
end

-- Every number a code holds, as its two letters.
local TWO = {}
for value = 0, 1023 do
	local high, low = floor(value / 32) + 1, value % 32 + 1
	TWO[value] = string.sub(LETTERS, high, high) .. string.sub(LETTERS, low, low)
end

-- Two letters worked out from the rest, so a slip is noticed.
local function check_letters(body)
	local sum = 7
	for i, letter in { string.byte(body, 1, -1) } do
		sum = (sum * 33 + WORTH[letter] + 1 + i) % 1021
	end
	return TWO[sum]
end

--- A build as a short code to share, such as `0104-0302-0K7Q`.
function Rules.code(book, build)
	local numbers = Rules.numbers(book, build)
	local pairs_of, last = { TWO[floor(numbers.weapon) % 1024], TWO[floor(numbers.finish) % 1024] }, 2
	for index, number in numbers.slots do
		pairs_of[index + 2] = TWO[floor(number) % 1024]
		if number > 0 then
			last = index + 2
		end
	end
	local body = table.concat(pairs_of, "", 1, last)
	body ..= check_letters(body)
	-- In fours, with a dash between.
	local out = string.gsub(body, "....", "%0-")
	return if #body % 4 == 0 then string.sub(out, 1, -2) else out
end

--- The build a code says, or nil and why it can't be read. Spaces, dashes
--- and lower case don't matter, and I, L and O are read as 1, 1 and 0.
function Rules.read_code(book, code)
	if type(code) ~= "string" or #code > 64 then
		return nil, "that isn't a build code"
	end
	local text = string.upper(code)
	text = string.gsub(text, "[%s%-]", "")
	if string.find(text, "[ILO]") then
		text = string.gsub(text, "[IL]", "1")
		text = string.gsub(text, "O", "0")
	end
	if #text < 6 or #text % 2 ~= 0 or #text > 6 + Rules.MOST_SLOTS * 2 or string.match(text, "[^0-9A-HJKMNP-TV-Z]") then
		return nil, "that isn't a build code"
	end
	local body = string.sub(text, 1, -3)
	if check_letters(body) ~= string.sub(text, -2) then
		return nil, "a letter of that code is wrong: check it and try again"
	end
	local letters, values = { string.byte(body, 1, -1) }, {}
	for at = 1, #letters, 2 do
		table.insert(values, WORTH[letters[at]] * 32 + WORTH[letters[at + 1]])
	end
	local weapon, finish = table.remove(values, 1), table.remove(values, 1)
	local build, off = Rules.from_numbers(book, { weapon = weapon, finish = finish, slots = values })
	if not build then
		return nil, "that code is for a weapon this game doesn't have"
	end
	return build, nil, off
end

local DASH = string.byte("-")

--- The build of a code a game keeps for itself, as `Rules.code` wrote it for
--- a build that was settled. It is read many times while a player works, so
--- its last letters aren't checked and nothing is settled again: a code from
--- anywhere else goes through `Rules.read_code`.
function Rules.read_kept(book, code)
	local values, count, high = {}, 0, nil
	for _, letter in { string.byte(code, 1, -1) } do
		if letter ~= DASH then
			local worth = WORTH[letter]
			if not worth then
				return (Rules.read_code(book, code))
			elseif high then
				count += 1
				values[count] = high * 32 + worth
				high = nil
			else
				high = worth
			end
		end
	end
	-- The last two letters are the check.
	return numbered(book, values[1], values[2], values, 3, count - 1)
end

--------------------------------------------------------------------------------
-- What is wrong with a kit
--------------------------------------------------------------------------------

local function is_id(id)
	return type(id) == "string" and #id <= 40 and string.match(id, "^[a-z][a-z0-9_]*$") ~= nil
end

local function is_colour(hex)
	return type(hex) == "string" and string.match(hex, "^#%x%x%x%x%x%x$") ~= nil
end
Rules.is_id = is_id
Rules.is_colour = is_colour

--- Everything wrong with a kit, worst first: each `{ level, rule, where,
--- what, fix }`, where `level` is `stops` for a kit that won't work as
--- written and `look` for something worth a look. At most `most` (100).
function Rules.check(kit, most)
	local stops, looks = {}, {}
	local function say(level, rule, where, what, fix)
		table.insert(if level == "stops" then stops else looks,
			{ level = level, rule = rule, where = where, what = what, fix = fix })
	end
	if type(kit) ~= "table" then
		say("stops", "not_a_kit", "kit", "This isn't a weapon kit.", "Give a table with weapons, slots and parts.")
		return stops
	end
	if kit.format ~= Rules.FORMAT then
		say("stops", "format", "kit", `This kit says format {tostring(kit.format)}, and these rules read format {Rules.FORMAT}.`,
			`Set format to {Rules.FORMAT}.`)
	end
	if kit.health ~= nil and not (type(kit.health) == "number" and kit.health > 0) then
		say("stops", "health", "kit", "health must be a number above 0.", "Give the health a usual enemy has, such as 100.")
	end

	-- Every list: tables with an id of their own and, where numbers are
	-- kept in saves and codes, a number of their own.
	for _, list in { "weapons", "slots", "parts", "finishes", "builds" } do
		local entries = kit[list]
		if entries ~= nil and type(entries) ~= "table" then
			say("stops", "list", list, `{list} must be a list.`, `Write {list} as a list of tables.`)
		elseif entries then
			if #entries > Rules.MOST[list] then
				say("stops", "too_many", list, `The kit has {#entries} {list}, and {Rules.MOST[list]} is the most.`,
					`Take some {list} out, or split the kit in two.`)
			end
			local ids, numbers = {}, {}
			for at, entry in entries do
				local where = `{list} {tostring(at)}`
				if type(entry) ~= "table" then
					say("stops", "entry", where, `{where} isn't a table.`, "Give it an id and a name.")
				else
					if not is_id(entry.id) then
						say("stops", "id", where, `{where} has no usable id.`,
							"Give it an id of lower-case letters, digits and _, starting with a letter, at most 40.")
					elseif ids[entry.id] then
						say("stops", "same_id", entry.id, `Two {list} are called {entry.id}.`, "Give each an id of its own.")
					else
						ids[entry.id] = true
						where = entry.id
					end
					if type(entry.name) ~= "string" or entry.name == "" then
						say("look", "name", where, `{where} has no name for players to read.`, "Give it a short name.")
					end
					if list ~= "slots" and list ~= "builds" then
						local number = entry.number
						if type(number) ~= "number" or number % 1 ~= 0 or number < 1 or number > Rules.MOST_NUMBER then
							say("stops", "number", where, `{where} has no number of its own.`,
								`Give it a whole number from 1 to {Rules.MOST_NUMBER} no other of the {list} has or had: saves and codes keep it.`)
						elseif numbers[number] then
							say("stops", "same_number", where, `{where} has the same number as {numbers[number]}: {number}.`,
								"Give the newer one a number never used before, so old saves and codes still read right.")
						else
							numbers[number] = where
						end
					end
				end
			end
		end
	end
	if type(kit.weapons) ~= "table" or #kit.weapons == 0 then
		say("stops", "no_weapons", "kit", "The kit has no weapons.", "Add a weapon with its slots and stats.")
	end
	if #stops > 0 then
		-- The rest reads the lists by id, which only helps once they are right.
		for _, entry in looks do
			table.insert(stops, entry)
		end
		return stops
	end

	local book = Rules.open(kit)
	local function called(entry)
		return if type(entry.name) == "string" and entry.name ~= "" then entry.name else entry.id
	end
	local function part_called(id)
		return if book.part[id] then called(book.part[id]) else tostring(id)
	end
	local words = {}
	for _, weapon in book.weapons do
		words[weapon.id] = true
		if weapon.class then
			words[weapon.class] = true
		end
		for _, tag in weapon.tags or {} do
			words[tag] = true
		end
	end
	local part_words = {}
	for _, part in book.parts do
		part_words[part.id] = true
		for _, tag in part.tags or {} do
			part_words[tag] = true
		end
	end
	local function near(word, from)
		local names = {}
		for name in from do
			table.insert(names, name)
		end
		table.sort(names)
		local found = Rules.nearest(word, names)
		return if found then ` The nearest is {found}.` else ""
	end

	-- The slots with nothing to go in them, and the weapons that have each.
	local bare = {}
	for _, weapon in book.weapons do
		for _, slot in weapon.slots or {} do
			if not book.slot[slot] then
				say("stops", "no_slot", weapon.id, `{called(weapon)} has a slot called {tostring(slot)} the kit doesn't list.`,
					`Add {tostring(slot)} to slots, or take it off {called(weapon)}.{near(slot, book.slot)}`)
			end
		end
		if #(weapon.slots or {}) == 0 then
			say("look", "no_slots", weapon.id, `{called(weapon)} has no slots, so nothing can go on it.`, "Give it a barrel, a sight or a grip.")
		end
		for id, value in weapon.stats or {} do
			local stat = STAT[id]
			if not stat then
				say("stops", "no_stat", weapon.id, `{called(weapon)} has a stat called {tostring(id)}, which there isn't.`,
					`Use one of the workshop's stats.{near(id, STAT)}`)
			elseif stat.kind == "number" and (type(value) ~= "number" or value < stat.min or value > stat.max) then
				say("stops", "stat_range", weapon.id, `{called(weapon)}'s {string.lower(STAT[id].name)} is {tostring(value)}.`,
					`Give a number from {plain(stat.min)} to {plain(stat.max)}.`)
			elseif stat.kind == "bool" and type(value) ~= "boolean" then
				say("stops", "stat_range", weapon.id, `{called(weapon)}'s {string.lower(STAT[id].name)} is {tostring(value)}.`, "Give true or false.")
			elseif stat.kind == "choice" and not has(stat.options, value) then
				say("stops", "stat_range", weapon.id, `{called(weapon)}'s {string.lower(STAT[id].name)} is {tostring(value)}.`,
					`Give one of {table.concat(stat.options, ", ")}.`)
			end
		end
		-- Count the slots as the rules add them, without the cap.
		local seen, count, queue = {}, 0, {}
		for _, slot in weapon.slots or {} do
			table.insert(queue, slot)
		end
		while #queue > 0 do
			local slot = table.remove(queue)
			if not seen[slot] then
				seen[slot] = true
				count += 1
				for _, part in book.parts do
					if part.slot == slot and Rules.made_for(weapon, part) then
						for _, added in part.adds or {} do
							table.insert(queue, added)
						end
					end
				end
			end
		end
		if count > Rules.MOST_SLOTS then
			say("stops", "too_many_slots", weapon.id,
				`{called(weapon)} can have {count} slots with every part's own, and {Rules.MOST_SLOTS} is the most.`,
				"Take a slot off it, or have a part add fewer.")
		end
		for slot in seen do
			if book.slot[slot] and #Rules.parts_for(book, weapon, slot) == 0 then
				bare[slot] = bare[slot] or {}
				table.insert(bare[slot], called(weapon))
			end
		end
		if weapon.finish and not book.finish[weapon.finish] then
			say("stops", "no_finish", weapon.id, `{called(weapon)} starts in a finish called {weapon.finish} the kit doesn't have.`,
				`Add it to finishes.{near(weapon.finish, book.finish)}`)
		end
		local own = { weapon = weapon.id, parts = weapon.starts or {} }
		local _, off = Rules.settle(book, own)
		for _, entry in off do
			say("stops", "starts", weapon.id, `{called(weapon)} starts with {part_called(entry.part)}, but {entry.why}.`,
				"Start it with a part that goes on it.")
		end
	end
	for _, slot in book.slots do
		local on = bare[slot.id]
		local some = false
		for _, part in book.parts do
			some = some or part.slot == slot.id
		end
		-- A slot no part is for yet only waits for its first one.
		if on and some then
			local whose = if #on > 3 then `{#on} weapons` else table.concat(on, " or ")
			say("look", "empty_slot", slot.id, `None of the {called(slot)} parts goes on {whose}, so players don't see that slot there.`,
				`Make one of them for it, or take the slot off.`)
		end
	end

	for _, part in book.parts do
		if not book.slot[part.slot] then
			say("stops", "part_slot", part.id, `{called(part)} goes in a slot called {tostring(part.slot)} the kit doesn't list.`,
				`Name one of the kit's slots.{near(part.slot, book.slot)}`)
		end
		for id, change in part.changes or {} do
			local read, why = Rules.read_change(id, change)
			if not read then
				say("stops", "change", part.id, `{called(part)}: {why}.`, "Write it as the format says.")
			elseif read.how == "set" and type(read.by) == "number" and (read.by < STAT[id].min or read.by > STAT[id].max) then
				say("stops", "change", part.id, `{called(part)} sets {string.lower(STAT[id].name)} to {plain(read.by)}.`,
					`Set it from {plain(STAT[id].min)} to {plain(STAT[id].max)}.`)
			end
		end
		for _, word in part.fits or {} do
			if not words[word] then
				say("stops", "fits", part.id, `{called(part)} fits {tostring(word)}, which is no weapon, class or tag here.`,
					`Name a weapon's id, class or tag.{near(word, words)}`)
			end
		end
		for _, word in part.needs or {} do
			if not part_words[word] and not words[word] then
				say("stops", "needs", part.id, `{called(part)} needs {tostring(word)}, which nothing here is.`,
					`Name a part's id or tag.{near(word, part_words)}`)
			end
		end
		for _, word in part.blocks or {} do
			if not part_words[word] and not book.slot[word] then
				say("stops", "blocks", part.id, `{called(part)} blocks {tostring(word)}, which is no part, tag or slot here.`,
					`Name a part's id, a tag or a slot.{near(word, part_words)}`)
			elseif part_is(part, word) or part.slot == word then
				say("stops", "blocks_itself", part.id, `{called(part)} blocks {word}, which it is itself.`, "Take that word off.")
			end
		end
		for _, slot in part.adds or {} do
			if not book.slot[slot] then
				say("stops", "adds", part.id, `{called(part)} adds a slot called {tostring(slot)} the kit doesn't list.`,
					`Add it to slots.{near(slot, book.slot)}`)
			elseif slot == part.slot then
				say("stops", "adds", part.id, `{called(part)} adds the slot it sits in.`, "Have it add another slot.")
			end
		end
		local on_any = false
		for _, weapon in book.weapons do
			if Rules.made_for(weapon, part) and has(Rules.every_slot(book, weapon), part.slot) then
				on_any = true
			end
		end
		if not on_any and book.slot[part.slot] then
			say("look", "goes_nowhere", part.id, `{called(part)} goes on no weapon: none it fits has a {called(book.slot[part.slot])} slot.`,
				`Turn that slot on for one of its weapons, or change what it fits.`)
		end
		if next(part.changes or {}) == nil and #(part.adds or {}) == 0 and not part.for_looks then
			say("look", "does_nothing", part.id, `{called(part)} changes nothing about how a weapon plays.`,
				"Give it a change, or set for_looks when that is all it is for.")
		end
		local unlock = part.unlock
		if unlock ~= nil and type(unlock) ~= "table" then
			say("stops", "unlock", part.id, `{called(part)}'s unlock must be a table.`, "Write { level = 5 }, { price = 200 } or { find = true }.")
		end
	end

	for _, finish in book.finishes do
		for name, hex in finish.colours or {} do
			if not is_colour(hex) then
				say("stops", "colour", finish.id, `{called(finish)}'s {tostring(name)} colour is {tostring(hex)}.`, "Write it as #RRGGBB.")
			end
		end
	end

	for _, build in book.builds do
		if not book.weapon[build.weapon] then
			say("stops", "build", build.id, `{called(build)} is for a weapon called {tostring(build.weapon)} the kit doesn't have.`,
				`Name one of its weapons.{near(build.weapon, book.weapon)}`)
		else
			local _, off = Rules.settle(book, build)
			for _, entry in off do
				say("stops", "build", build.id, `{called(build)} has {part_called(entry.part)} on it, but {entry.why}.`, "Take it off the build.")
			end
			if build.finish and not book.finish[build.finish] then
				say("stops", "build", build.id, `{called(build)} wears a finish called {build.finish} the kit doesn't have.`,
					`Name one of its finishes.{near(build.finish, book.finish)}`)
			end
		end
	end

	for _, entry in looks do
		table.insert(stops, entry)
	end
	local cut = {}
	for at = 1, min(#stops, most or 100) do
		cut[at] = stops[at]
	end
	return cut
end

return Rules
