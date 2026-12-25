-- Trying the book without playing: what a hero comes to at a level, and
-- what a loot table gives when it is rolled many times.
local Rules = require("game/rules")
local Forms = require("./forms")
local Heroes = require("./heroes")
local util = require("./util")

local Trials = {}

-- What a list or a picker of the window keeps, as an id.
local function picked(value): string?
	return util.given(if type(value) == "table" then value.value else value)
end

--- What the Try it page is set to: a hero's `class`, `level` and `gear`,
--- and the `table` a chest holds with its `loot_level`, `luck` and `seed`.
function Trials.chosen(B)
	local panel = studio.read_panel({ part = "try" }) or {}
	local class = B.by.classes[picked(panel.try_class) or ""] or B.classes[1]
	local loot = B.by.loot[picked(panel.roll_table) or ""] or B.loot[1]
	local gear = {}
	for _, one in panel.try_gear or {} do
		local id = picked(one)
		if id and B.by.items[id] then
			table.insert(gear, id)
		end
	end
	return {
		class = class and class.id,
		level = panel.try_level or 10,
		gear = gear,
		table = loot and loot.id,
		loot_level = panel.roll_level or 10,
		luck = panel.roll_luck or 0,
		seed = tonumber(string.match(panel.roll_again or "", "%d+$")) or 0,
	}
end

local HURTS = { shot = true, area = true, around = true, cone = true, chain = true, dash = true, self = true }

-- What one ability does each second to one foe when it is used as soon as
-- it is ready, with critical hits and the damage stats worked in. An area
-- that stays is counted for as long as it stays.
local function a_second(B, sheet, now): number
	local entry = now.entry
	if not HURTS[entry.kind] or (entry.kind == "self" and not entry.heals) then
		return 0
	end
	local strikes = if entry.kind == "shot" or entry.kind == "area" then now.shots else 1
	if entry.kind == "area" and now.lasts > 0 then
		strikes *= 1 + math.floor(now.lasts / entry.every)
	end
	local each = now.amount * strikes
	if not entry.heals then
		each *= Rules.driven(B, sheet, "damage", 100) / 100
		each *= 1 + math.clamp(now.crit_chance, 0, 100) / 100 * now.crit_damage / 100
	end
	return each / math.max(0.25, now.cooldown + now.cast)
end

-- A hero's sheet with what each ability it knows does.
local function worked(B, hero)
	local sheet = Rules.sheet(B, hero)
	local abilities, all = {}, 0
	for _, id in sheet.known do
		local now = Rules.ability(B, sheet, id)
		local second = a_second(B, sheet, now)
		if not now.entry.heals then
			all += second
		end
		table.insert(abilities, { now = now, second = second })
	end
	return sheet, abilities, all
end

local function tenths(number: number): number
	return math.floor(number * 10 + 0.5) / 10
end

-- The two numbers worth drawing as a hero grows, each with its name and its
-- rows: what a fight turns on, or the two stats that grow the most.
local function charts(out, fights: boolean)
	local lines = {}
	if fights then
		lines = {
			{ name = "Health", of = function(row) return row.health end },
			{ name = "Damage a second", of = function(row) return row.a_second end },
		}
	else
		local first, last = out.by_level[1].stats, out.by_level[#out.by_level].stats
		local by_growth = {}
		for at, stat in out.stats do
			local from, to = first[stat.id], last[stat.id]
			if to ~= from then
				table.insert(by_growth, { at = at, stat = stat, grown = math.abs(to - from) / math.max(1, math.abs(from)) })
			end
		end
		table.sort(by_growth, function(a, b)
			return if a.grown ~= b.grown then a.grown > b.grown else a.at < b.at
		end)
		for at = 1, math.min(2, #by_growth) do
			local stat = by_growth[at].stat
			table.insert(lines, { name = stat.name, of = function(row) return row.stats[stat.id] end })
		end
	end
	local drawn = {}
	for at, called in { "first", "second" } do
		local line, rows = lines[at], {}
		if line then
			for _, row in out.by_level do
				table.insert(rows, { level = row.level, value = line.of(row) })
			end
		end
		drawn[called] = { name = if line then line.name else "", rows = rows }
	end
	return drawn
end

--- A hero worked out: `{ class, level, skills, stats, gear, tough, fierce }`, with the
--- skill points it would have spent for it when `skills` is left out.
function Trials.hero(B, how)
	local hero, left = Heroes.build(B, how)
	local sheet, abilities, all = worked(B, hero)
	local class = B.by.classes[hero.class or ""]
	-- A foe may have a share of these, or many times them.
	local tough, fierce = (how.tough or 100) / 100, (how.fierce or 100) / 100
	local health = Rules.driven(B, sheet, "max_health", 100) * tough
	all *= fierce
	local out = { level = hero.level, class = hero.class or "", stats = {}, abilities = {}, skills = {}, by_level = {} }
	for _, stat in B.stats do
		if stat.shown ~= "hidden" then
			table.insert(out.stats, {
				id = stat.id,
				name = stat.name,
				picture = Forms.picture(Forms.icon(B, "stats", stat)),
				value = Rules.written(sheet.stats[stat.id]) .. (if stat.shown == "percent" then "%" else ""),
			})
		end
	end
	for _, one in abilities do
		local now = one.now
		local entry = now.entry
		local plain = entry.kind == "summon" or entry.kind == "own"
		table.insert(out.abilities, {
			id = entry.id,
			name = entry.name,
			picture = Forms.picture(Forms.icon(B, "abilities", entry)),
			does = if plain then "" else `{Rules.written(now.amount)}{if entry.heals then " healed" else ""}{if now.shots > 1 then ` × {now.shots}` else ""}`,
			cost = if now.cost > 0 then `{Rules.written(now.cost)} {now.bar or ""}` else "",
			ready = `{Rules.written(now.cooldown)} s`,
			second = if one.second > 0 then Rules.written(one.second) else "",
		})
	end
	local learnt = {}
	for _, skill in B.skills do
		local rank = hero.ranks[skill.id] or 0
		if rank > 0 then
			out.skills[skill.id] = rank
			table.insert(learnt, if skill.ranks > 1 then `{skill.name} {rank}` else skill.name)
		end
	end
	out.learnt = if #learnt == 0 then "No skills learnt yet." else `Has learnt {util.listed(learnt)}.`
	out.points = if left > 0 then `{util.count(left, "skill point")} to spend.` elseif left < 0 then `That is {util.count(-left, "skill point")} more than it has by then.` else ""
	local fights = not Rules.peaceful(B)
	if fights then
		out.health = math.floor(health + 0.5)
		out.a_second = tenths(all)
	end

	-- How one of its class grows, spending its skill points as they come,
	-- on as many levels as a chart has room for: its health and what it
	-- deals, or its own stats in a game where nothing fights.
	local most = math.min(B.levels.most, 2000)
	for level = 1, most, math.max(1, math.ceil(most / 24)) do
		local then_hero = Heroes.build(B, { class = how.class, level = level, gear = how.gear })
		local then_sheet, _, then_all = worked(B, then_hero)
		local row = { level = level }
		if fights then
			row.health = math.floor(Rules.driven(B, then_sheet, "max_health", 100) * tough + 0.5)
			row.a_second = tenths(then_all * fierce)
		else
			row.stats = {}
			for _, stat in out.stats do
				row.stats[stat.id] = tenths(then_sheet.stats[stat.id])
			end
		end
		table.insert(out.by_level, row)
	end
	out.charts = charts(out, fights)
	out.name = `Level {hero.level} {if class then class.name else "hero"}`
	local using_all = "every ability used as soon as it is ready"
	local words = {}
	if fights then
		if all > 0 then
			table.insert(words, `{Rules.written(health)} health, and {Rules.written(all)} damage a second with {using_all}.`)
			using_all = "that"
		else
			table.insert(words, `{Rules.written(health)} health, and no ability that deals damage yet.`)
		end
	elseif #out.stats > 0 then
		local each = {}
		for _, stat in out.stats do
			table.insert(each, `{stat.name} {stat.value}`)
		end
		table.insert(words, `{table.concat(each, ", ")}.`)
	end
	-- Whether its bars keep up with using all of them.
	for _, bar in Rules.bars(B) do
		local takes = 0
		for _, one in abilities do
			if one.now.bar == bar then
				takes += one.now.cost / math.max(0.25, one.now.cooldown + one.now.cast)
			end
		end
		local net = takes - Rules.driven(B, sheet, "bar_regen", 1, bar)
		local most = Rules.driven(B, sheet, "max_bar", 100, bar)
		if takes > 0 then
			table.insert(words, if net > 0 then `Its {bar} would run dry after {Rules.written(most / net)} seconds of {using_all}.` else `Its {bar} keeps up with {using_all}.`)
		end
	end
	if fights and all > 0 then
		local left_of = Rules.left_of_hit(Rules.driven(B, sheet, "defence", 0)) / 100
		table.insert(words, `One just like it would fall to that in {Rules.written(health / (all * left_of))} seconds.`)
	end
	out.words = table.concat(words, " ")
	return out
end

-- A stream of numbers from 0 up to 1, the same for the same seed.
local function numbers_from(seed: number)
	seed = (math.floor(seed) * 7919 + 104729) % 2147483647
	return function()
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
end

local function counted(count: number, name: string): string
	return if count > 1 then `{count} × {name}` else name
end

--- A loot table rolled `times` times for something of `level`, its finder
--- having `luck` percent: how often each thing comes, how rare gear is, and
--- one roll as a player would find it.
function Trials.loot(B, how)
	local loot = B.by.loot[how.table or ""]
	if not loot then
		error(`The book has no loot table called {tostring(how.table)}.`, 0)
	end
	local level = math.max(1, math.floor(how.level or 1))
	local luck = math.max(0, how.luck or 0)
	local times = math.clamp(math.floor(how.times or 500), 1, 2000)
	local random = numbers_from((how.seed or 0) + 1)
	local seen, order, ranks, gear, empty, worth = {}, {}, {}, 0, 0, 0
	for _ = 1, times do
		local found = Rules.roll_table(B, loot.id, level, luck, random)
		local here = {}
		if #found == 0 then
			empty += 1
		end
		for _, one in found do
			local row = seen[one.item]
			if not row then
				row = { item = one.item, rolls = 0, count = 0 }
				seen[one.item] = row
				table.insert(order, row)
			end
			row.count += one.count
			if not here[one.item] then
				here[one.item] = true
				row.rolls += 1
			end
			local item = B.by.items[one.item]
			if item and item.gear and #B.rarities > 0 then
				local numbers = Rules.roll_gear(B, one.item, level, luck, one.rarity, random)
				ranks[numbers.rarity] = (ranks[numbers.rarity] or 0) + 1
				gear += 1
				worth += Rules.price(B, one.item, numbers)
			elseif item then
				worth += Rules.price(B, one.item, {}) * one.count
			end
		end
	end
	table.sort(order, function(a, b)
		return if a.rolls ~= b.rolls then a.rolls > b.rolls else a.item < b.item
	end)
	local out = { table = loot.id, name = loot.name, level = level, luck = luck, times = times, drops = {}, rarities = {}, one = {} }
	for _, row in order do
		local item = B.by.items[row.item]
		table.insert(out.drops, {
			id = row.item,
			name = if item then item.name else Rules.plain_name(row.item),
			picture = Forms.picture(if item then Forms.icon(B, "items", item) else "bag"),
			chance = math.floor(row.rolls / times * 1000 + 0.5) / 1000,
			each = if row.count / times < 0.1 then string.format("%.2f", row.count / times) else Rules.written(row.count / times),
		})
	end
	for _, rarity in B.rarities do
		if gear > 0 then
			table.insert(out.rarities, {
				id = rarity.id,
				name = rarity.name,
				share = math.floor((ranks[rarity.n] or 0) / gear * 1000 + 0.5) / 10,
			})
		end
	end
	-- One roll, as it would lie on the ground.
	local lucky = numbers_from((how.seed or 0) + 500009)
	for _, one in Rules.roll_table(B, loot.id, level, luck, lucky) do
		local item = B.by.items[one.item]
		local rolled = item and item.gear and #B.rarities > 0
		local numbers = if rolled then Rules.roll_gear(B, one.item, level, luck, one.rarity, lucky) else {}
		local rarity = B.numbered.rarities[numbers.rarity or 0]
		table.insert(out.one, {
			name = counted(one.count, if item then Rules.gear_name(B, one.item, numbers) else Rules.plain_name(one.item)),
			picture = Forms.picture(if item then Forms.icon(B, "items", item) else "bag"),
			rarity = if rarity then rarity.name else "",
			says = if item then table.concat(Rules.gear_lines(B, one.item, numbers), ", ") else "",
		})
	end
	local xp = if loot.steps then Rules.work_out(loot.steps, { level = level }) else 0
	local parts = {}
	if xp > 0 then
		table.insert(parts, `{Rules.written(xp)} experience`)
	end
	if worth > 0 or xp == 0 then
		table.insert(parts, `things worth {Rules.written(worth / times)}`)
	end
	out.xp = math.floor(xp + 0.5)
	out.words = `Each time gives {util.listed(parts)} on average{if empty > 0 then `, and nothing to pick up {Rules.written(empty / times * 100)}% of the time` else ""}.`
	return out
end

return Trials
