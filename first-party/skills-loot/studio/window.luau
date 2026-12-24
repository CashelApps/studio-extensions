-- The window's own tool: it answers everything the window shows, fills and
-- reads its forms, and saves them into the game's book. Everything it can
-- change `write_book` changes too, so an assistant has no need of it.
local Begin = require("./begin")
local Board = require("./board")
local Change = require("./change")
local Forms = require("./forms")
local Giving = require("./giving")
local Rules = require("game/rules")
local Uses = require("./uses")
local Icons = require("./screens/icons")
local Looks = require("./screens/looks")
local Write = require("./screens/write")
local Writing = require("./writing")
local util = require("./util")

-- The panels that keep the window's values. The abilities' page keeps its
-- own, under names no other panel has.
local BOOK, ABILITIES = "book", "abilities"

local function panel_of(key: string): string
	return if string.match(key, "^ability_") or string.match(key, "^buff_") then ABILITIES else BOOK
end

-- Every value of both panels as one table.
local function read_panels()
	local all = {}
	for _, part in { BOOK, ABILITIES } do
		for key, value in studio.read_panel({ part = part }) or {} do
			if panel_of(key) == part then
				all[key] = value
			end
		end
	end
	return all
end

-- Keeps every value of both, a panel none of whose values changed left be.
local function write_panels(panel, before)
	for _, part in { BOOK, ABILITIES } do
		local state, changed = {}, false
		for key, value in panel do
			if panel_of(key) == part then
				state[key] = value
				changed = changed or before[key] ~= value
			end
		end
		for key in before do
			changed = changed or (panel_of(key) == part and panel[key] == nil)
		end
		if changed then
			studio.write_panel({ part = part, state = state })
		end
	end
end

local function words_for(list, id: string): string
	for _, row in list do
		if row[1] == id then
			return row[2]
		end
	end
	return ""
end

local function name_of(B, section: string, id): string
	local entry = id and B.by[section] and B.by[section][id]
	return if entry then entry.name else Rules.plain_name(id or "")
end

local function names_of(B, section: string, ids): string
	local names = {}
	for _, id in ids or {} do
		table.insert(names, name_of(B, section, id))
	end
	return table.concat(names, ", ")
end

----------------------------------------------------- the rows of each page

local DRIVES = {
	nothing = "Formulas",
	max_health = "Health",
	health_regen = "Healing",
	max_bar = "Bar",
	bar_regen = "Bar refill",
	damage = "Damage",
	defence = "Defence",
	resist = "Resists",
	speed = "Speed",
	crit_chance = "Critical chance",
	crit_damage = "Critical damage",
	haste = "Haste",
	leech = "Leech",
	luck = "Luck",
	xp_gain = "Experience",
}

local KINDS = {
	shot = "Shot",
	area = "Area",
	around = "Around",
	cone = "Cone",
	chain = "Chain",
	self = "Self",
	dash = "Dash",
	summon = "Summon",
	own = "Own script",
}

-- Which of an ability's fields each kind uses, so its form shows no other.
local USES = {
	shot = { "reach", "radius", "speed", "shots", "spread", "homing", "pierces", "object" },
	area = { "reach", "radius", "shots", "lasts", "every", "object" },
	around = { "radius" },
	cone = { "reach", "angle" },
	chain = { "reach", "radius", "jumps" },
	self = { "radius" },
	dash = { "reach", "speed", "radius" },
	summon = { "shots", "lasts", "object" },
	own = {},
}
local USED = { "reach", "radius", "angle", "speed", "shots", "spread", "homing", "pierces", "jumps", "lasts", "every", "object", "strikes" }

local ROWS = {}

function ROWS.stats(B, stat)
	local much
	if stat.steps then
		much = stat.formula
	else
		local grows = if stat.each_level ~= 0 then `, {if stat.each_level > 0 then "+" else ""}{Rules.written(stat.each_level)} a level` else ""
		much = Rules.written(stat.start) .. grows
	end
	local drives = DRIVES[stat.drives] or stat.drives
	if stat.drives == "max_bar" or stat.drives == "bar_regen" then
		drives = `{Rules.plain_name(stat.bar)}{if stat.drives == "bar_regen" then " refill" else ""}`
	elseif stat.drives == "resist" then
		drives = `Resists {stat.against}`
	end
	return { says = if stat.drives == "nothing" then much else `{drives}: {much}` }
end

function ROWS.classes(B, class)
	local knows = names_of(B, "abilities", class.abilities)
	local trees = if #class.trees == 0 then "Every tree" else names_of(B, "trees", class.trees)
	return { says = class.about, knows = if knows == "" then "No abilities yet" else knows, trees = trees }
end

function ROWS.trees(B, tree)
	return { says = util.count(#tree.skills, "skill") }
end

function ROWS.abilities(B, ability)
	local says = { KINDS[ability.kind] or ability.kind }
	if ability.cost > 0 then
		table.insert(says, `{Rules.written(ability.cost)} {if ability.bar ~= "" then ability.bar else Rules.bars(B)[1] or ""}`)
	end
	if ability.cooldown > 0 then
		table.insert(says, `{Rules.written(ability.cooldown)} s`)
	end
	return { says = table.concat(says, ", ") }
end

function ROWS.buffs(B, buff)
	return { says = table.concat(Rules.gives_lines(B, buff.gives, 1), ", ") }
end

function ROWS.rarities(B, rarity, sums)
	return {
		chance = if sums.rarities > 0 then rarity.weight / sums.rarities else 0,
		affixes = rarity.affixes,
		power = `×{Rules.written(rarity.power)}`,
		beam = if rarity.beam then "Beam" else "",
	}
end

function ROWS.affixes(B, affix, sums)
	local mark = if affix.percent then "%" else ""
	local grows = if affix.each_level ~= 0 then `, +{Rules.written(affix.each_level)}{mark} a level` else ""
	return {
		word = if affix.goes == "before" then `{affix.name} sword` else `Sword {affix.name}`,
		says = `+{Rules.written(affix.from)} to {Rules.written(affix.to)}{mark} {name_of(B, "stats", affix.stat)}{grows}`,
		fits = if #affix.on == 0 then "Everything" else table.concat(affix.on, ", "),
		chance = if sums.affixes > 0 then affix.weight / sums.affixes else 0,
	}
end

function ROWS.items(B, item)
	local says = Rules.gives_lines(B, item.gives, 1)
	if item.damage > 0 then
		table.insert(says, 1, `{Rules.written(item.damage)} damage`)
	end
	return {
		kind = Rules.plain_name(item.kind),
		says = table.concat(says, ", "),
		rolls = if item.rarity then name_of(B, "rarities", item.rarity) elseif item.gear then "Rolled" else "Plain",
		level = item.needs_level,
	}
end

function ROWS.loot(B, loot)
	local names = {}
	for _, list in { loot.always, loot.drops } do
		for _, row in list do
			local name = if row.table then name_of(B, "loot", row.table) else name_of(B, "items", row.item)
			if not table.find(names, name) then
				table.insert(names, name)
			end
		end
	end
	return {
		says = if #names > 5 then `{table.concat(names, ", ", 1, 5)} and {#names - 5} more` else table.concat(names, ", "),
		rolls = loot.rolls,
		xp = tostring(loot.xp),
	}
end

local function rows_of(B, section: string, panel)
	local rows = {}
	local was = panel[`{Forms.PREFIX[section]}_was`]
	local sums = { rarities = 0, affixes = 0 }
	for name in sums do
		for _, one in B[name] do
			sums[name] += one.weight
		end
	end
	for _, entry in B[section] do
		local row = ROWS[section](B, entry, sums)
		row.id = entry.id
		row.name = entry.name
		row.on = entry.id == was
		row.picture = Forms.entry_picture(B, section, entry)
		table.insert(rows, row)
	end
	return rows
end

--------------------------------------------------------- the open forms

-- A hero to try an ability on: of a class that can come to know it, at the
-- level it opens at or a little on.
local function user_of(B, ability)
	local taught = {}
	for _, skill in B.skills do
		for _, give in skill.gives do
			if give.ability == ability.id and give.change == "" then
				taught[skill.tree] = skill.id
			end
		end
	end
	local found, skill = nil, nil
	for _, class in B.classes do
		if table.find(class.abilities, ability.id) then
			found, skill = class, nil
			break
		end
		for tree, id in taught do
			if not found and (#class.trees == 0 or table.find(class.trees, tree)) then
				found, skill = class, id
			end
		end
	end
	local level = math.min(B.levels.most, math.max(10, ability.needs_level))
	return { level = level, class = if found then found.id else nil, ranks = if skill then { [skill] = 1 } else {} }, found
end

local function ability_words(B, ability): string
	local hero, class = user_of(B, ability)
	local sheet = Rules.sheet(B, hero)
	local now = Rules.ability(B, sheet, ability.id)
	local parts = {}
	if ability.kind ~= "summon" and ability.kind ~= "own" then
		local each = if now.shots > 1 then ` with each of {now.shots}` else ""
		table.insert(parts, `{if ability.heals then "heals" else "does"} {Rules.written(now.amount)}{if ability.heals then "" else " damage"}{each}`)
	end
	if now.cost > 0 then
		table.insert(parts, `costs {Rules.written(now.cost)} {now.bar or ""}`)
	end
	table.insert(parts, `is ready again after {Rules.written(now.cooldown)} s`)
	return `For a level {hero.level} {if class then class.name else "hero"} it {util.listed(parts)}.`
end

-- What a row of a list says, without what isn't the kind its field takes.
local function plain_row(kind: string, row)
	local out = {}
	for _, field in Rules.rows_of(kind) do
		local takes = if field[2] == "number" or field[2] == "whole" then "number" else "string"
		if type(row[field[1]]) == takes then
			out[field[1]] = row[field[1]]
		end
	end
	return if out.stat or out.ability or out.item or out.table then out else nil
end

-- What a field that names other entries says in the book. The rules leave
-- out a name the book hasn't got, and a form keeps it, so saving a form
-- nobody changed changes nothing.
local function names_written(kind: string, raw, read)
	if kind == "ref" then
		return if type(raw) == "string" then raw else read
	elseif type(raw) ~= "table" then
		return read
	end
	local out = {}
	for _, one in ipairs(raw) do
		if kind == "refs" or kind == "words" then
			one = if type(one) == "string" then one else nil
		else
			one = if type(one) == "table" then plain_row(kind, one) else nil
		end
		if one ~= nil then
			table.insert(out, one)
		end
	end
	return out
end

local NAMES = { ref = true, refs = true, words = true, gives = true, drops = true }

-- An entry as whoever wrote it left it: with the fields the rules fill in
-- for it left empty (an item is called what its object is, and an ability
-- reaches whom one of its kind usually does), and every name it gives.
local function as_written(given, section: string, entry)
	local raw = {}
	local lists = { given[section] }
	if section == "skills" then
		for _, tree in given.trees or {} do
			table.insert(lists, type(tree) == "table" and tree.skills or {})
		end
	end
	for _, list in lists do
		for _, one in list do
			if type(one) == "table" and one.id == entry.id then
				raw = one
			end
		end
	end
	local out = util.with(entry, nil)
	for _, field in Forms.fields(section) do
		local name, kind = field[1], field[2]
		if NAMES[kind] then
			out[name] = names_written(kind, raw[name], entry[name])
			if kind == "drops" then
				out.always = names_written(kind, raw.always, entry.always)
			end
		end
	end
	if section == "items" then
		out.name = if type(raw.name) == "string" then raw.name else ""
	elseif section == "abilities" then
		out.targets = if type(raw.targets) == "string" then raw.targets else ""
	end
	return out
end

local function same(a, b): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function is_open(panel, section: string): boolean
	return util.given(panel[`{Forms.PREFIX[section]}_title`]) ~= nil
end

-- Whether a section's open form says something the book doesn't yet.
local function is_changed(panel, B, given, section: string): boolean
	if not is_open(panel, section) then
		return false
	end
	local now = Forms.read(panel, section)
	local as_filled = {}
	if section == "levels" then
		Forms.fill(as_filled, B, section, B.levels, "")
	else
		local was = util.given(panel[`{Forms.PREFIX[section]}_was`])
		local entry = was and B.by[section][was]
		if not entry then
			return util.given(now.name) ~= nil
		end
		Forms.fill(as_filled, B, section, as_written(given, section, entry), "")
		if section == "skills" then
			as_filled.skill_tree = entry.tree
		end
	end
	return not same(now, Forms.read(as_filled, section))
end

-- What the open forms show beside their fields, worked out from the book
-- as it would be with them saved.
local function open_forms(panel, given)
	local with = table.clone(given)
	local open, entries = {}, {}
	for section in Forms.PREFIX do
		if section == "levels" then
			if is_open(panel, "levels") then
				with.levels = Forms.read(panel, "levels")
			end
		elseif is_open(panel, section) then
			local entry = Forms.read(panel, section)
			for name, value in entry do
				if type(value) == "table" and next(value) == nil then
					entry[name] = nil
				end
			end
			if entry.id and entry.id ~= "" then
				open[section], entries[section] = entry.id, entry
			end
		end
	end
	local function put(list, entry)
		local out, there = {}, false
		for _, one in list or {} do
			local same = type(one) == "table" and one.id == entry.id
			if same then
				there = true
				-- Its number, its place and its skills are not on the form.
				local merged = table.clone(entry)
				for _, name in { "n", "at", "skills" } do
					merged[name] = one[name]
				end
				table.insert(out, merged)
			else
				table.insert(out, one)
			end
		end
		if not there then
			table.insert(out, entry)
		end
		return out
	end
	for section, entry in entries do
		if section ~= "skills" then
			with[section] = put(with[section], entry)
		end
	end
	if entries.skills then
		local entry = table.clone(entries.skills)
		local on = entry.tree
		entry.tree = nil
		local trees = {}
		for _, tree in with.trees or {} do
			local copy = table.clone(tree)
			if type(tree) == "table" and tree.id == on then
				copy.skills = put(tree.skills, entry)
			end
			table.insert(trees, copy)
		end
		with.trees = trees
	end
	return if next(open) ~= nil or with.levels ~= given.levels then Rules.read(with) else nil, open
end

local function used_by(B, section: string, id: string): string
	local names = Uses.of(B, section, id)
	if #names == 0 then
		return "Nothing uses it yet."
	end
	return `Used by {if #names > 6 then `{table.concat(names, ", ", 1, 6)} and {#names - 6} more` else util.listed(names)}.`
end

-- A piece of an item at each rarity, the same every time it is looked at.
local function samples(B, item)
	local rows = {}
	if not item.gear or #B.rarities == 0 then
		return rows
	end
	for i, rarity in B.rarities do
		if item.rarity == nil or item.rarity == rarity.id then
			local seed = i * 7919 + #item.id * 131
			local function random()
				seed = (seed * 48271) % 2147483647
				return seed / 2147483647
			end
			local only = table.clone(B)
			only.rarities = { rarity }
			local numbers = Rules.roll_gear(only, item.id, math.max(5, item.needs_level), 0, nil, random)
			table.insert(rows, {
				rarity = rarity.name,
				tone = Forms.tone(rarity.colour),
				name = Rules.gear_name(B, item.id, numbers),
				says = table.concat(Rules.gear_lines(B, item.id, numbers), ", "),
				worth = Rules.written(Rules.price(B, item.id, numbers)),
			})
		end
	end
	return rows
end

local function level_rows(B)
	local rows, total = {}, 0
	local most = B.levels.most
	local step = math.max(1, math.ceil(most / 60))
	for level = 1, most do
		local takes = Rules.xp_for(B, level)
		if (level - 1) % step == 0 or level == most then
			-- Nothing comes after the last level, so nothing leads there.
			table.insert(rows, { level = level, takes = if level < most then takes else nil, total = total })
		end
		total += takes
		if level > 2000 then
			break
		end
	end
	return rows, total
end

-------------------------------------------------- everything it shows

local PAGES = {
	{ "stats", "stats", "Stats", "stat", nil },
	{ "classes", "classes", "Classes", "class", "classes" },
	{ "trees", "skills", "Skills", "skill", nil },
	{ "abilities", "abilities", "Abilities", "ability", "abilities" },
	{ "items", "items", "Items", "item", nil },
	{ "loot", "loot", "Loot tables", "table", nil },
}
local PAGE_ICON = { stats = "fist", classes = "hero", trees = "leaf", abilities = "flame", items = "sword", loot = "box" }

-- What a form shows beside its fields with nothing in it.
local function form_of(icon: string, more)
	return util.with({ picture = Forms.picture(icon), wrong = "", changed = false, kept = false }, more or {})
end

local function blank()
	return {
		ready = false,
		empty = true,
		cards = {},
		problems = {},
		fine = false,
		problem_words = "",
		stat = form_of("star", { about = "", used = "", bar = false, resists = false }),
		class = form_of("hero"),
		tree = form_of("star", { id = "", name = "", stale = false, moved = false, some = false }),
		skill = form_of("star", { words = "" }),
		ability = form_of("star", { about = "", used = "", now = "", uses = {} }),
		buff = form_of("up"),
		rarity = form_of("gem"),
		affix = form_of("gem", { now = "" }),
		item = form_of("bag", { samples = {}, rolls = false }),
		loot_table = form_of("box"),
		levels = form_of("star", { rows = {}, words = "", open = false, shut = true }),
		formula_words = "",
		nothing_open = true,
		nothing_rolled = true,
		screens = { written = false, look = "", words = "" },
	}
end

local function look(panel)
	local out = blank()
	for _, section in Rules.SECTIONS do
		out[section.name] = {}
	end
	out.skills = {}
	for _, name in USED do
		out.ability.uses[name] = false
	end
	local book = Begin.open()
	if not book then
		return out
	end
	local given = book:given()
	local B = Rules.read(given)
	out.ready, out.empty = true, false
	for _, section in Rules.SECTIONS do
		out[section.name] = rows_of(B, section.name, panel)
	end
	for _, page in PAGES do
		local count = #B[page[2]]
		table.insert(out.cards, {
			page = page[1],
			name = page[3],
			count = count,
			says = util.count(count, page[4], page[5]),
			picture = Forms.picture(PAGE_ICON[page[1]]),
		})
	end
	for i, problem in B.problems do
		if i <= 60 then
			local section = Writing.SECTIONS[problem.section]
			table.insert(out.problems, {
				where = if section then Rules.plain_name(section.one) else Rules.plain_name(problem.section),
				name = if problem.id ~= "" then name_of(B, problem.section, problem.id) else "",
				says = `{if problem.field ~= "" then `{Rules.plain_name(problem.field)} ` else ""}{problem.says}`,
				of = problem.section,
				id = problem.id,
			})
		end
	end
	out.fine = #B.problems == 0
	out.problem_words = if out.fine then "" elseif #B.problems == 1 then "One thing in the book needs a look" else `{#B.problems} things in the book need a look`
	local ids = {}
	for _, stat in B.stats do
		table.insert(ids, stat.id)
	end
	-- What a formula may name, in the words its field shows under it.
	out.formula_words = `A formula may use {util.listed({ "level", table.unpack(ids) })}.`

	-- The skill tree on the board.
	local on = B.by.trees[Board.tree(panel) or ""] or B.trees[1]
	if on then
		out.tree.id, out.tree.name, out.tree.some = on.id, on.name, true
		for _, row in out.trees do
			row.on = row.id == on.id
		end
		local cards, items = Board.of(B, on.id)
		out.tree.stale = not (same(cards, panel.board_cards or {}) and same(items, panel.board_items or {}))
		out.tree.moved = Board.tree(panel) == on.id and Board.is_moved(panel, B)
	end

	for section, of in Forms.PREFIX do
		local into = if section == "loot" then out.loot_table else out[of]
		into.changed = is_changed(panel, B, given, section)
		into.kept = is_open(panel, section) and util.given(panel[`{of}_was`]) ~= nil
	end
	out.levels.open = is_open(panel, "levels")
	out.levels.shut = not out.levels.open
	out.nothing_open = not (is_open(panel, "abilities") or is_open(panel, "buffs"))
	out.nothing_rolled = not (is_open(panel, "rarities") or is_open(panel, "affixes"))

	local with, open = open_forms(panel, given)
	with = with or B
	for section, id in open do
		local entry = with.by[section][id]
		local of = Forms.PREFIX[section]
		local into = if section == "loot" then out.loot_table else out[of]
		into.wrong = Uses.wrong(with, section, id)
		if entry then
			into.picture = Forms.entry_picture(with, section, entry)
			if section == "stats" then
				into.about = words_for(Rules.DRIVES, entry.drives)
				into.used = `Formulas call it {id}. {used_by(with, "stats", id)}`
				into.bar = entry.drives == "max_bar" or entry.drives == "bar_regen"
				into.resists = entry.drives == "resist"
			elseif section == "abilities" then
				into.about = words_for(Rules.KINDS, entry.kind)
				into.used = used_by(with, "abilities", id)
				into.now = ability_words(with, entry)
				into.uses.strikes = entry.kind ~= "summon" and entry.kind ~= "own"
				for _, name in USES[entry.kind] or {} do
					into.uses[name] = true
				end
				if entry.shots < 2 then
					into.uses.spread = false
				end
				if entry.kind == "area" and entry.lasts == 0 then
					into.uses.every = false
				end
			elseif section == "skills" then
				local one, all = Rules.gives_lines(with, entry.gives, 1), Rules.gives_lines(with, entry.gives, entry.ranks)
				if #one > 0 then
					into.words = if entry.ranks > 1 then `One rank: {table.concat(one, ", ")}. All {entry.ranks}: {table.concat(all, ", ")}.` else `It gives {table.concat(one, ", ")}.`
				end
			elseif section == "affixes" then
				local function at(level)
					local low, high = Rules.affix_value(entry, 0, level), Rules.affix_value(entry, 999, level)
					return `{Rules.written(low)} to {Rules.written(high)}`
				end
				into.now = `Gives {at(1)} on a level 1 item and {at(20)} on a level 20 one.`
			elseif section == "items" then
				into.samples = samples(with, entry)
				into.rolls = #into.samples > 0
			end
		end
	end
	local rows, total = level_rows(with)
	out.levels.rows = rows
	out.levels.words = `Level {with.levels.most} takes {Rules.written(total)} experience in all, and gives {Rules.points_at(with, with.levels.most)} skill points.`
	out.levels.wrong = Uses.wrong(with, "levels", "")
	local last = Write.last()
	if last then
		local style = Looks.by[last.look or Looks.IDS[1]]
		out.screens.written, out.screens.look = true, last.look or Looks.IDS[1]
		out.screens.words = `The game's screens are in the {if style then style.name else last.look} look.`
	end
	return out
end

--------------------------------------------------------- finding rows

local function find(args)
	local book = Begin.open()
	if not book then
		return { rows = {} }
	end
	local B = Rules.read(book:given())
	local wanted = string.lower(args.search or "")
	local rows, taken = {}, {}
	local function add(value, label, detail, icon)
		if #rows < 64 and not taken[value] and string.find(string.lower(`{label} {value}`), wanted, 1, true) then
			taken[value] = true
			table.insert(rows, { value = value, label = label, detail = if detail ~= "" then string.sub(detail, 1, 80) else nil, icon = icon })
		end
	end
	local of = args.of
	if of == "gives" or of == "amounts" then
		for _, stat in B.stats do
			add(`stat:{stat.id}`, stat.name, if of == "gives" then "Stat" else DRIVES[stat.drives] or "", "chart")
		end
		if of == "gives" then
			for _, ability in B.abilities do
				add(`ability:{ability.id}`, ability.name, "Ability", "bolt")
			end
		end
	elseif of == "drops" then
		for _, item in B.items do
			add(`item:{item.id}`, item.name, Rules.plain_name(item.kind), "bag")
		end
		for _, loot in B.loot do
			add(`table:{loot.id}`, loot.name, "Loot table", "layers")
		end
	elseif of == "kinds" then
		for _, item in B.items do
			if item.kind ~= "" then
				add(item.kind, Rules.plain_name(item.kind), "", "bag")
			end
		end
	elseif B[of] then
		for _, entry in B[of] do
			local detail = ""
			if of == "skills" then
				detail = name_of(B, "trees", entry.tree)
			elseif of == "abilities" then
				detail = KINDS[entry.kind] or ""
			elseif of == "items" then
				detail = Rules.plain_name(entry.kind)
			end
			add(entry.id, entry.name, detail)
		end
	end
	return { rows = rows }
end

----------------------------------------------------------- what it does

-- The entry a press is about: what a row, a card or an arg names.
local function which(args): string?
	return util.given(args.id) or util.given(args.card) or (args.row and util.given(args.row.id))
end

-- How strong the Overview page makes something, in percent of a hero's
-- health and damage. "As suits it" leaves both to what it is.
local STRENGTH = {
	crowd = { tough = 15, fierce = 20 },
	even = { tough = 100, fierce = 100 },
	elite = { tough = 250, fierce = 60 },
	boss = { tough = 1000, fierce = 80 },
}

-- The section whose form shares a page with another's.
local BESIDE = { abilities = "buffs", buffs = "abilities", rarities = "affixes", affixes = "rarities", trees = "skills", skills = "trees" }

-- The id one of the window's lists keeps.
local function picked_id(value): string?
	return util.given(if type(value) == "table" then value.value else value)
end

local function one_of(section: string): string
	return Writing.SECTIONS[section].one
end

function run(input)
	local args = input.arguments or {}
	local act = args["do"]
	if act == "find" then
		return find(args)
	end
	local panel = read_panels()
	if not act then
		return look(panel)
	end

	local before = table.clone(panel)
	local function keep()
		write_panels(panel, before)
	end
	if act == "open" then
		return { says = "", page = args.page }
	end
	if act == "again" then
		-- Another number rolls other dice.
		local try = studio.read_panel({ part = "try" }) or {}
		try.roll_again = `Roll {(tonumber(string.match(try.roll_again or "", "%d+$")) or 1) + 1}`
		studio.write_panel({ part = "try", state = try })
		return { says = "" }
	end
	local book = Change.open()
	if act == "hero" or act == "loot" then
		local id = util.given(panel.give_object)
		if not id then
			error("Pick the object first.", 0)
		end
		if act == "loot" then
			return Giving.loot(book, id, {
				table = picked_id(panel.give_table),
				when = if panel.give_when == "suits" then nil else util.given(panel.give_when),
				into = util.given(panel.give_into),
			})
		end
		local strength = STRENGTH[panel.give_strength] or {}
		return Giving.hero(book, id, {
			class = picked_id(panel.give_class),
			level = panel.give_level,
			varies = panel.give_varies,
			tough = strength.tough,
			fierce = strength.fierce,
		})
	end
	local B = Rules.read(book:given())
	if not panel.board_cards then
		Board.draw(panel, B)
	end
	if act == "tree" then
		Board.draw(panel, B, which(args) or Board.tree(panel))
		keep()
		return { says = "" }
	elseif act == "places" then
		Change.write(book, { skills = Board.places(panel, B) })
		local done = Change.finish(book, B.problems, { reason = "Skills and Loot moves the tree's skills" })
		Board.draw(panel, done.B, Board.tree(panel))
		keep()
		return { says = `Kept where {name_of(B, "trees", Board.tree(panel))}'s skills stand.` }
	end

	local section = util.given(args.of) or (args.row and args.row.of)
	if not section or not Forms.PREFIX[section] then
		error("There is nothing there to open.", 0)
	end
	local page = Forms.PAGE[section]

	-- Puts what a section's form says in the book, and answers so in words.
	local function save(which_one: string): string
		local of = Forms.PREFIX[which_one]
		local entry, was = Forms.read(panel, which_one)
		if which_one == "levels" then
			Change.write(book, { levels = entry })
		else
			if not util.given(entry.id) then
				error(`Give the {one_of(which_one)} a name first.`, 0)
			end
			if not was and B.by[which_one][entry.id] then
				error(`The book has a {one_of(which_one)} called {entry.id} already. Give this one another name.`, 0)
			end
			Change.write(book, { [which_one] = { entry } })
		end
		local done = Change.finish(book, B.problems, { reason = `Skills and Loot saves {if which_one == "levels" then "how heroes grow" else `the {one_of(which_one)} {entry.name or entry.id}`}` })
		B = done.B
		if which_one == "levels" then
			Forms.fill(panel, B, "levels", B.levels, "How heroes grow")
		else
			local now = B.by[which_one][entry.id]
			panel[`{of}_was`] = entry.id
			panel[`{of}_title`] = if now then now.name else entry.id
		end
		if which_one == "skills" then
			Board.draw(panel, B, entry.tree, { card = entry.id })
		else
			Board.draw(panel, B, if which_one == "trees" then entry.id else Board.tree(panel))
		end
		local says = Change.words(done)
		table.insert(says, 1, if done.same then "Nothing had changed." elseif which_one == "levels" then "Saved how heroes grow." else `Saved {panel[`{of}_title`]}.`)
		return table.concat(says, " ")
	end
	-- Makes room for another entry on a page: the one that was open is saved
	-- if it was changed, so moving on never loses anything.
	local function make_room(): string
		local says = {}
		for _, one in { section, BESIDE[section] } do
			if is_changed(panel, B, book:given(), one) then
				table.insert(says, save(one))
			end
			Forms.clear(panel, one)
		end
		return table.concat(says, " ")
	end

	if act == "edit" and section == "levels" then
		Forms.fill(panel, B, "levels", B.levels, "How heroes grow")
		keep()
		return { says = "", page = page }
	elseif act == "edit" or act == "copy" then
		local id = which(args) or panel[`{Forms.PREFIX[section]}_was`]
		local says = make_room()
		local found = B.by[section][id or ""]
		if not found then
			error(`The book has no {one_of(section)} called {tostring(id)}.`, 0)
		end
		local entry = as_written(book:given(), section, found)
		local title = found.name
		if act == "copy" then
			title = string.sub(found.name, 1, 35) .. " copy"
			entry = util.with(entry, { name = title })
			entry.id = nil
		end
		Forms.fill(panel, B, section, entry, title)
		if section == "skills" then
			panel.skill_tree = { value = entry.tree, label = name_of(B, "trees", entry.tree) }
			if Board.tree(panel) ~= entry.tree then
				Board.draw(panel, B, entry.tree, { card = id })
			end
		end
		keep()
		return { says = says, page = page }
	elseif act == "new" then
		local says = make_room()
		Forms.fill(panel, B, section, nil, `New {one_of(section)}`)
		if section == "skills" then
			local tree = B.by.trees[Board.tree(panel) or ""] or B.trees[1]
			if not tree then
				error("Make a skill tree first: a skill stands on one.", 0)
			end
			panel.skill_tree = { value = tree.id, label = tree.name }
		end
		keep()
		return { says = says, page = page }
	elseif act == "close" then
		Forms.clear(panel, section)
		keep()
		return { says = "" }
	elseif act == "add" then
		local missing = Forms.add_row(panel, B, section)
		if missing then
			error(missing, 0)
		end
		keep()
		return { says = "" }
	elseif act == "change" or act == "drop" then
		local at = Forms.row_at(panel, section, args.row or {})
		if not at then
			error("That row isn't there any more.", 0)
		end
		if act == "change" then
			Forms.open_row(panel, B, section, at)
		else
			Forms.drop(panel, section, at)
		end
		keep()
		return { says = "" }
	elseif act == "save" then
		local says = save(section)
		keep()
		return { says = says }
	elseif act == "remove" then
		local of = Forms.PREFIX[section]
		local id = which(args) or panel[`{of}_was`]
		if not util.given(id) then
			Forms.clear(panel, section)
			keep()
			return { says = "" }
		end
		local name = name_of(B, section, id)
		Change.write(book, {}, { [section] = { id } })
		local done = Change.finish(book, B.problems, { reason = `Skills and Loot takes out the {one_of(section)} {name}` })
		if panel[`{of}_was`] == id then
			Forms.clear(panel, section)
		end
		Board.draw(panel, done.B, Board.tree(panel))
		keep()
		local says = Change.words(done)
		table.insert(says, 1, `Took {name} out of the book.`)
		return { says = table.concat(says, " ") }
	end
	error(`The window can't {tostring(act)}.`, 0)
end
