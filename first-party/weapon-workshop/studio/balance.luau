-- What a maker wants to know about a kit before players find it out: which
-- parts are never worth picking, which are always picked, which cost
-- nothing, and how far the best builds pull ahead.
--
-- Like `game/rules.luau`, this file knows no engine: it takes a book from
-- `Rules.open` and gives plain tables back.

local Rules = require("game/rules")

local Balance = {}

local MOST_BUILDS = 1200

--- How far apart a weapon's builds are compared by a fight, in metres: half
--- as far as it keeps all of its damage, and never across a street.
function Balance.metres(weapon): number
	return math.clamp(math.floor(Rules.base(weapon).full_damage_to / 2), 4, 20)
end

-- The same numbers every run, so a report only changes when the kit does.
local function dice(seed)
	local at = seed
	return function(sides)
		at = (at * 16807) % 2147483647
		return at % sides + 1
	end
end

-- What a part does to each stat that has a better way, as one number to
-- compare: more is better. Nil for a stat of taste.
local function effect(id, change, base)
	local stat = Rules.STAT[id]
	if stat.kind ~= "number" or stat.better == 0 then
		return nil
	end
	local value = base[id]
	if change ~= nil then
		local read = Rules.read_change(id, change)
		if read then
			if read.how == "set" then
				value = read.by
			elseif read.how == "add" then
				value += read.by
			else
				value *= read.by
			end
		end
	end
	return value * stat.better
end

local function same_words(a, b)
	a, b = a or {}, b or {}
	if #a ~= #b then
		return false
	end
	for _, word in a do
		if not table.find(b, word) then
			return false
		end
	end
	return true
end

-- Whether part `a` does nothing better than `b` and something worse, on
-- every weapon both go on. Parts that differ in taste aren't compared.
local function outdone(book, weapon, a, b)
	if #(a.adds or {}) > 0 or not same_words(a.needs, b.needs) or not same_words(b.blocks, a.blocks) then
		return false
	end
	local base = Rules.base(weapon)
	local worse = false
	for _, stat in Rules.STATS do
		local one, other = a.changes and a.changes[stat.id], b.changes and b.changes[stat.id]
		if stat.kind ~= "number" or stat.better == 0 then
			if one ~= other then
				return false
			end
		else
			local x, y = effect(stat.id, one, base), effect(stat.id, other, base)
			if x > y + 1e-9 then
				return false
			elseif x < y - 1e-9 then
				worse = true
			end
		end
	end
	return worse
end

-- A part asks something of a player before it is theirs: a level, a price.
local function dearness(part)
	local unlock = part.unlock or {}
	return (unlock.level or 0) * 100 + (unlock.price or 0) + (if unlock.find then 50 else 0)
end

local function overall(ratings)
	local total = 0
	for _, rating in ratings do
		total += rating.value
	end
	return if #ratings > 0 then total / #ratings else 0
end
Balance.overall = overall

--- Every build of a weapon when there are few enough, or an even spread of
--- them. Gives the builds and whether that is all of them.
function Balance.builds(book, weapon, most)
	most = most or MOST_BUILDS
	local slots = Rules.every_slot(book, weapon)
	local choices, count = {}, 1
	for at, slot in slots do
		choices[at] = Rules.parts_for(book, weapon, slot)
		count *= #choices[at] + 1
	end
	local out, seen = {}, {}
	local function add(parts)
		local build = Rules.settle(book, { weapon = weapon.id, parts = parts })
		local key = ""
		for _, slot in slots do
			key ..= (build.parts[slot] or "-") .. " "
		end
		if not seen[key] then
			seen[key] = true
			table.insert(out, build)
		end
	end
	if count <= most then
		for number = 0, count - 1 do
			local parts, rest = {}, number
			for at, slot in slots do
				local sides = #choices[at] + 1
				local pick = rest % sides
				rest = (rest - pick) / sides
				parts[slot] = if pick > 0 then choices[at][pick].id else nil
			end
			add(parts)
		end
		return out, true
	end
	add({})
	-- One part alone, for every part, so none is left out of the sample.
	for at, slot in slots do
		for _, part in choices[at] do
			add({ [slot] = part.id })
		end
	end
	local roll = dice(20011)
	for _ = 1, most - #out do
		local parts = {}
		for at, slot in slots do
			local pick = roll(#choices[at] + 1)
			parts[slot] = if pick > 1 then choices[at][pick - 1].id else nil
		end
		add(parts)
	end
	return out, false
end

--- How one weapon's builds compare. Gives `{ all, count, metres, ratings,
--- fastest, slowest, best, parts }`: for each rating its lowest, own and highest value and the
--- builds that reach them, the builds that win a fight soonest and last, and
--- for each part how its builds do beside those without it.
function Balance.weapon(book, weapon, most)
	local builds, all = Balance.builds(book, weapon, most)
	local own = Rules.start(book, weapon.id)
	local metres = Balance.metres(weapon)
	local out = { all = all, count = #builds, metres = metres, ratings = {}, parts = {} }
	for at, rating in Rules.ratings(book, Rules.stats(book, own)) do
		out.ratings[at] = {
			id = rating.id, name = rating.name, own = rating.value,
			low = rating.value, high = rating.value, low_build = own, high_build = own,
		}
	end
	local with = {}
	local scored = {}
	for _, build in builds do
		local stats = Rules.stats(book, build)
		local ratings = Rules.ratings(book, stats)
		local score = overall(ratings)
		table.insert(scored, { build = build, score = score })
		for at, rating in ratings do
			local row = out.ratings[at]
			if rating.value < row.low then
				row.low, row.low_build = rating.value, build
			end
			if rating.value > row.high then
				row.high, row.high_build = rating.value, build
			end
		end
		local time = Rules.fight_time(stats, book.health, metres)
		if time and (not out.fastest or time < out.fastest.time) then
			out.fastest = { time = time, build = build }
		end
		if time and (not out.slowest or time > out.slowest.time) then
			out.slowest = { time = time, build = build }
		end
		for _, slot in Rules.open_slots(book, build) do
			local key = slot.id .. "/" .. (build.parts[slot.id] or "")
			local row = with[key] or { sum = 0, count = 0 }
			row.sum += score
			row.count += 1
			with[key] = row
		end
	end
	table.sort(scored, function(a, b)
		return a.score > b.score
	end)
	out.best = scored[1]
	-- The top tenth: a part nearly all of them wear is one nobody skips.
	local top = math.max(3, math.floor(#scored / 10))
	local worn = {}
	for at = 1, math.min(top, #scored) do
		for slot, part in scored[at].build.parts do
			worn[part] = (worn[part] or 0) + 1
		end
	end
	for _, slot in Rules.every_slot(book, weapon) do
		local options = Rules.parts_for(book, weapon, slot)
		local bare = with[slot .. "/"]
		for _, part in options do
			local row = with[slot .. "/" .. part.id]
			table.insert(out.parts, {
				id = part.id,
				slot = slot,
				options = #options,
				score = if row then row.sum / row.count else 0,
				gain = if row and bare then row.sum / row.count - bare.sum / bare.count else 0,
				in_best = (worn[part.id] or 0) / math.min(top, #scored),
			})
		end
	end
	return out
end

--- What is unfair or dull in a kit: each `{ rule, where, weapon, what, fix }`.
function Balance.findings(book, reports)
	local out, said = {}, {}
	local function say(rule, where, weapon, what, fix)
		local key = rule .. where .. (if rule == "outdone" or rule == "no_cost" or rule == "only_costs" then "" else weapon)
		if not said[key] then
			said[key] = true
			table.insert(out, { rule = rule, where = where, weapon = weapon, what = what, fix = fix })
		end
	end
	for _, part in book.parts do
		local good, bad, taste = 0, 0, 0
		for id, change in part.changes or {} do
			local read = Rules.read_change(id, change)
			local helps = Rules.helps(id, read)
			if read and read.how == "set" and type(read.by) == "number" then
				taste += 1
			elseif helps > 0 then
				good += 1
			elseif helps < 0 then
				bad += 1
			else
				taste += 1
			end
		end
		if good > 0 and bad == 0 and taste == 0 and dearness(part) == 0 then
			say("no_cost", part.id, "", `{part.name} only helps, so there is never a reason to leave it off.`,
				"Give it a cost, such as a slower aim or a louder shot, or have players earn it.")
		elseif bad > 0 and good == 0 and taste == 0 and #(part.adds or {}) == 0 then
			say("only_costs", part.id, "", `{part.name} only makes a weapon worse.`, "Give it something it is good at.")
		end
	end
	for _, weapon in book.weapons do
		for _, slot in Rules.every_slot(book, weapon) do
			local options = Rules.parts_for(book, weapon, slot)
			for _, a in options do
				for _, b in options do
					if a ~= b and dearness(b) <= dearness(a) and outdone(book, weapon, a, b) then
						say("outdone", a.id, weapon.id, `{a.name} is never worth picking: {b.name} does everything it does, better.`,
							`Give {a.name} one thing it does best, or have players earn {b.name} later.`)
					end
				end
			end
		end
		local report = reports and reports[weapon.id]
		if report then
			for _, row in report.parts do
				if row.options >= 3 and row.in_best >= 0.95 and row.gain >= 2 and report.count >= 12 then
					say("always_picked", row.id, weapon.id,
						`Nearly all of the best {weapon.name} builds wear {book.part[row.id].name}.`,
						"Give it a bigger cost, or the other parts in its slot more to offer.")
				end
			end
			if report.fastest and report.slowest and report.fastest.time > 0 and report.slowest.time / report.fastest.time >= 3 then
				say("wide", weapon.id, weapon.id,
					`The {weapon.name}'s best build wins a fight at {report.metres} m {Rules.plain(math.floor(report.slowest.time / report.fastest.time * 10 + 0.5) / 10)} times sooner than its worst.`,
					"Make the damage, fire rate and pellet changes smaller; let parts change handling instead.")
			end
		end
	end
	return out
end

--- The damage of each weapon's build at even steps of distance, for a
--- chart: rows of `{ metres, <weapon id> = damage }`.
function Balance.damage_rows(entries, most_metres, steps)
	local out = {}
	for step = 0, steps do
		local metres = most_metres * step / steps
		local row = { metres = `{Rules.plain(math.floor(metres + 0.5))} m` }
		for _, entry in entries do
			row[entry.id] = math.floor(Rules.damage_at(entry.stats, metres) * 10 + 0.5) / 10
		end
		table.insert(out, row)
	end
	return out
end

return Balance
