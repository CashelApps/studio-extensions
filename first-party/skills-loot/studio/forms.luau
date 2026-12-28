-- The window's forms: what stands in them for an entry of the book, and
-- the entry they say. Every field of a section has a value of the window
-- named after both, `stat_name`, `ability_cooldown`, except its number,
-- which the book gives, and a skill's place, which the tree's board keeps.
--
-- A list of what something gives, what a loot table drops and what a class
-- starts with is a table of rows with a line under it that adds one.
local Rules = require("game/rules")
local Icons = require("./screens/icons")
local Writing = require("./writing")
local util = require("./util")

local Forms = {}

--- What each section's values are named with.
Forms.PREFIX = {
	stats = "stat",
	classes = "class",
	trees = "tree",
	skills = "skill",
	abilities = "ability",
	buffs = "buff",
	rarities = "rarity",
	affixes = "affix",
	items = "item",
	loot = "loot",
	levels = "levels",
}

--- The page each section is on.
Forms.PAGE = {
	levels = "levels",
	stats = "stats",
	classes = "classes",
	trees = "trees",
	skills = "trees",
	abilities = "abilities",
	buffs = "abilities",
	rarities = "rarities",
	affixes = "rarities",
	items = "items",
	loot = "loot",
}

-- Fields no form fills in: the id, which `_was` shows, the number the book
-- gives, a skill's place on its tree, and the skills of a tree.
local HIDDEN = { id = true, n = true, at = true, skills = true }

-- What the button under a form's list says. A panel keeps only what it
-- shows, so the row being changed is in the button's own words.
local ADD, CHANGE = "Put in the list", "Change row %d"

--- The row a form's line changes, or nil when it adds one.
local function row_open(panel, of: string): number?
	return tonumber(string.match(panel[`{of}_row_do`] or "", "%d+$"))
end

-- A choice's empty word has a name in the window, as a list needs one.
local EMPTY = { targets = "usual", change = "teaches", icon = "suits" }
Forms.EMPTY = EMPTY

-- A class's start and growth share one table, and so do a loot table's
-- two lists.
local function is_shared(section: string, name: string): boolean
	return (section == "classes" and name == "each_level") or (section == "loot" and name == "always")
end

--- The window's name for a field.
function Forms.key(section: string, name: string): string
	return `{Forms.PREFIX[section]}_{name}`
end

--- The fields a section's form shows, each a row of `Rules.SECTIONS`.
function Forms.fields(section: string)
	local out = {}
	for _, field in Writing.SECTIONS[section].fields do
		if not HIDDEN[field[1]] and not is_shared(section, field[1]) then
			table.insert(out, field)
		end
	end
	return out
end

--- A picture of the plugin's for one of its drawings.
function Forms.picture(icon: string): string
	return `pictures/{if Icons.DRAWN[icon] then icon else "star"}.webp`
end

-- The Studio's badge colours, each with where it sits round the colour wheel.
local TONES = {
	{ "red", 0 }, { "orange", 28 }, { "yellow", 50 }, { "green", 110 }, { "teal", 165 },
	{ "cyan", 190 }, { "blue", 215 }, { "purple", 270 }, { "pink", 325 }, { "red", 360 },
}

--- The badge colour nearest to a `#rrggbb` one; `neutral` for greys.
function Forms.tone(colour: string?): string
	local r, g, b = string.match(colour or "", "^#(%x%x)(%x%x)(%x%x)")
	if not r then
		return "neutral"
	end
	r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
	local most, least = math.max(r, g, b), math.min(r, g, b)
	local span = most - least
	if span < 0.18 * math.max(most, 1) then
		return "neutral"
	end
	local hue = if most == r
		then ((g - b) / span) % 6
		elseif most == g then (b - r) / span + 2
		else (r - g) / span + 4
	local nearest, away = "neutral", math.huge
	for _, tone in TONES do
		local far = math.abs(hue * 60 - tone[2])
		if far < away then
			nearest, away = tone[1], far
		end
	end
	return nearest
end

--- The drawing that stands for an entry.
function Forms.icon(B, section: string, entry): string
	if section == "stats" then
		return Icons.of_stat(entry)
	elseif section == "classes" then
		return Icons.of_class(B, entry)
	elseif section == "trees" then
		return Icons.of_tree(B, entry)
	elseif section == "skills" then
		return Icons.of_skill(B, entry)
	elseif section == "abilities" then
		return Icons.of_ability(entry)
	elseif section == "items" then
		return Icons.of_item(entry)
	elseif section == "affixes" then
		return if B.by.stats[entry.stat] then Icons.of_stat(B.by.stats[entry.stat]) else "gem"
	elseif section == "buffs" then
		for _, ability in B.abilities do
			if ability.effect == entry.id then
				return Icons.of_ability(ability)
			end
		end
		return "up"
	end
	return "box"
end

--- The picture that stands for an entry: its drawing, and for a rarity a gem
--- of the colour nearest to its own.
function Forms.entry_picture(B, section: string, entry): string
	if section == "rarities" then
		return `pictures/gem-{Forms.tone(entry.colour)}.webp`
	end
	return Forms.picture(Forms.icon(B, section, entry))
end

local function name_of(B, section: string, id: string): string
	local entry = B.by[section] and B.by[section][id]
	return if entry and entry.name then entry.name else Rules.plain_name(id)
end

local function picked(B, section: string, id)
	return { value = id, label = string.sub(name_of(B, section, id), 1, 120) }
end

------------------------------------------------------- rows of a table

-- The words a number of an ability is called in the window.
Forms.CHANGES = {
	cost = "cost",
	cooldown = "seconds to be ready",
	cast = "seconds of winding up",
	reach = "reach",
	radius = "width",
	amount = "damage or healing",
	shots = "shots",
	pierces = "foes gone through",
	lasts = "seconds it lasts",
	jumps = "jumps",
	push = "push",
}

local function percent(n: number): string
	return `{if n > 0 then "+" else ""}{Rules.written(n)}%`
end

--- A row for one thing a skill, a buff or an item gives.
function Forms.gives_row(B, give)
	local row = {
		stat = give.stat or "",
		ability = give.ability or "",
		change = give.change or "",
		add = give.add or 0,
		percent = give.percent or 0,
	}
	local says = {}
	if row.stat ~= "" then
		local stat = B.by.stats[row.stat]
		row.what = name_of(B, "stats", row.stat)
		row.picture = Forms.picture(if stat then Icons.of_stat(stat) else "star")
		if row.add ~= 0 then
			table.insert(says, `{if row.add > 0 then "+" else ""}{Rules.written(row.add)}`)
		end
		if row.percent ~= 0 then
			table.insert(says, percent(row.percent))
		end
	else
		local ability = B.by.abilities[row.ability]
		row.what = name_of(B, "abilities", row.ability)
		row.picture = Forms.picture(if ability then Icons.of_ability(ability) else "star")
		if row.change == "" then
			table.insert(says, "Teaches it")
		else
			local of = Forms.CHANGES[row.change] or row.change
			if row.add ~= 0 then
				table.insert(says, `{if row.add > 0 then "+" else ""}{Rules.written(row.add)} {of}`)
			end
			if row.percent ~= 0 then
				table.insert(says, `{percent(row.percent)} {of}`)
			end
		end
	end
	row.says = if #says > 0 then table.concat(says, " and ") else "Nothing yet"
	return row
end

local function gives_of(row)
	local give = {}
	if util.given(row.stat) then
		give.stat = row.stat
	else
		give.ability = util.given(row.ability)
		if util.given(row.change) then
			give.change = row.change
		end
	end
	if (row.add or 0) ~= 0 then
		give.add = row.add
	end
	if (row.percent or 0) ~= 0 then
		give.percent = row.percent
	end
	return give
end

--- A row for one line of a loot table.
function Forms.drop_row(B, drop, always: boolean)
	local row = {
		item = drop.item or "",
		table = drop.table or "",
		from = drop.from or 1,
		to = drop.to or 0,
		weight = drop.weight or 10,
		needs_level = drop.needs_level or 0,
		rarity = drop.rarity or "",
		always = always,
	}
	if row.table ~= "" then
		row.what = name_of(B, "loot", row.table)
		row.picture = Forms.picture("box")
	else
		local item = B.by.items[row.item]
		row.what = if item then item.name else Rules.plain_name(row.item)
		row.picture = Forms.picture(if item then Icons.of_item(item) else "bag")
	end
	local more = {}
	if row.to > row.from then
		table.insert(more, `{row.from} to {row.to}`)
	elseif row.from > 1 then
		table.insert(more, `{row.from} at once`)
	end
	if row.needs_level > 0 then
		table.insert(more, `from level {row.needs_level}`)
	end
	if row.rarity ~= "" then
		table.insert(more, `{name_of(B, "rarities", row.rarity)} or better`)
	end
	row.says = table.concat(more, ", ")
	return row
end

--- Fills in how likely each of a loot table's rows is, from 0 to 1, for a
--- roll with no luck.
function Forms.chances(rows, nothing: number)
	local all = math.max(0, nothing or 0)
	for _, row in rows do
		if not row.always then
			all += row.weight
		end
	end
	for _, row in rows do
		row.chance = if row.always then 1 elseif all > 0 then math.floor(row.weight / all * 1000 + 0.5) / 1000 else 0
	end
	return rows
end

local function drop_of(row)
	local drop = {}
	if util.given(row.table) then
		drop.table = row.table
	else
		drop.item = util.given(row.item)
	end
	if row.from ~= 1 then
		drop.from = row.from
	end
	if (row.to or 0) > row.from then
		drop.to = row.to
	end
	if not row.always and row.weight ~= 10 then
		drop.weight = row.weight
	end
	if (row.needs_level or 0) > 0 then
		drop.needs_level = row.needs_level
	end
	drop.rarity = util.given(row.rarity)
	return drop
end

--- A row for one stat a class starts with or grows by.
function Forms.amount_row(B, id: string, start: number?, grows: number?)
	local stat = B.by.stats[id]
	return {
		stat = id,
		what = name_of(B, "stats", id),
		picture = Forms.picture(if stat then Icons.of_stat(stat) else "star"),
		start = start or (stat and stat.start) or 0,
		each_level = grows or (stat and stat.each_level) or 0,
		-- What the class leaves to the stat stays the stat's when saved.
		own_start = start ~= nil,
		own_growth = grows ~= nil,
	}
end

------------------------------------------------------- into the window

local function shown(B, section, field, value, entry)
	local name, kind = field[1], field[2]
	if kind == "gives" then
		local rows = {}
		for _, give in value or {} do
			table.insert(rows, Forms.gives_row(B, give))
		end
		return rows
	elseif kind == "drops" then
		local rows = {}
		for _, drop in entry.always or {} do
			table.insert(rows, Forms.drop_row(B, drop, true))
		end
		for _, drop in entry.drops or {} do
			table.insert(rows, Forms.drop_row(B, drop, false))
		end
		return Forms.chances(rows, entry.nothing)
	elseif kind == "amounts" then
		local rows = {}
		for _, stat in B.stats do
			local start, grows = (entry.stats or {})[stat.id], (entry.each_level or {})[stat.id]
			if start or grows then
				table.insert(rows, Forms.amount_row(B, stat.id, start, grows))
			end
		end
		return rows
	elseif kind == "ref" then
		return if util.given(value) then picked(B, field[4], value) else nil
	elseif kind == "refs" or kind == "words" then
		local list = {}
		for _, id in value or {} do
			table.insert(list, picked(B, if kind == "refs" then field[4] elseif section == "classes" then "items" else "", id))
		end
		return list
	elseif kind == "object" or kind == "asset" then
		return util.given(value)
	elseif kind == "formula" then
		return if value == nil then "" else tostring(value)
	elseif kind == "choice" or name == "icon" then
		return if value == "" then EMPTY[name] or "" else value
	elseif section == "stats" and name == "most" then
		-- A number box is never empty, so a limit that may be left out is
		-- words, and one nobody set is empty and not a billion.
		return if value == field[3] then "" else tostring(value)
	end
	return value
end

--- Puts an entry in the window's values, or, with none, a new empty one.
function Forms.fill(panel, B, section: string, entry, title: string)
	local of = Forms.PREFIX[section]
	for _, field in Forms.fields(section) do
		local value = if entry then entry[field[1]] else nil
		if value == nil then
			value = field[3]
		end
		panel[`{of}_{field[1]}`] = shown(B, section, field, value, entry or {})
	end
	if section ~= "levels" then
		panel[`{of}_was`] = if entry then entry.id or "" else ""
	end
	panel[`{of}_title`] = title
	-- The line that adds a row starts afresh.
	Forms.clear_line(panel, section)
end

--- Empties the line under a form's list, ready to add a row.
function Forms.clear_line(panel, section: string)
	local of = Forms.PREFIX[section]
	for _, key in { "what", "change", "add", "percent", "from", "to", "weight", "level", "rarity", "always", "start", "grows" } do
		panel[`{of}_row_{key}`] = nil
	end
	if Forms.ROWS[section] then
		panel[`{of}_row_do`] = ADD
	end
end

--- Shuts a section's form.
function Forms.clear(panel, section: string)
	local of = Forms.PREFIX[section]
	local keys = {}
	for key in panel do
		if string.sub(key, 1, #of + 1) == of .. "_" then
			table.insert(keys, key)
		end
	end
	for _, key in keys do
		panel[key] = nil
	end
end

------------------------------------------------------- out of the window

-- A number written in words is a number again.
local function said(text)
	text = string.match(text or "", "^%s*(.-)%s*$")
	return tonumber(text) or text
end

-- A number that may be left out, from a box of words. `label` is what the
-- window calls the box.
local function number_in(text, label: string): number?
	local value = said(text)
	if value == "" then
		return nil
	end
	if type(value) ~= "number" then
		error(`{label} takes a number, not "{value}".`, 0)
	end
	return value
end

local function values_of(list)
	local out = {}
	for _, one in list or {} do
		table.insert(out, if type(one) == "table" then one.value else one)
	end
	return out
end

--- The entry a section's form says, every field of it given, so one that
--- was emptied is taken out of the book. A new entry without an id is
--- called after its name.
function Forms.read(panel, section: string)
	local of = Forms.PREFIX[section]
	local entry = {}
	for _, field in Forms.fields(section) do
		local name, kind = field[1], field[2]
		local value = panel[`{of}_{name}`]
		if kind == "gives" then
			local rows = {}
			for _, row in value or {} do
				table.insert(rows, gives_of(row))
			end
			entry[name] = rows
		elseif kind == "drops" then
			entry.always, entry.drops = {}, {}
			for _, row in value or {} do
				table.insert(if row.always then entry.always else entry.drops, drop_of(row))
			end
		elseif kind == "amounts" then
			entry.stats, entry.each_level = {}, {}
			for _, row in value or {} do
				if row.own_start then
					entry.stats[row.stat] = row.start
				end
				if row.own_growth then
					entry.each_level[row.stat] = row.each_level
				end
			end
		elseif kind == "ref" then
			-- An empty list says a field is to be left out.
			entry[name] = if type(value) == "table" and value.value then value.value elseif type(value) == "string" and value ~= "" then value else {}
		elseif kind == "refs" or kind == "words" then
			entry[name] = values_of(value)
		elseif kind == "formula" then
			local words = said(value)
			entry[name] = if words == "" and field[3] ~= "" then field[3] else words
		elseif name == "icon" then
			entry[name] = if value == nil or value == EMPTY.icon then "" else value
		elseif kind == "text" or kind == "id" then
			entry[name] = string.match(value or "", "^%s*(.-)%s*$")
		elseif kind == "object" or kind == "asset" then
			entry[name] = value or ""
		elseif kind == "colour" then
			entry[name] = string.lower(string.sub(value or field[3], 1, 7))
		elseif kind == "choice" then
			entry[name] = if value == nil then field[3] elseif value == EMPTY[name] then "" else value
		elseif section == "stats" and name == "most" then
			entry[name] = number_in(value, "Never above") or field[3]
		elseif value == nil then
			entry[name] = if field[3] == nil then {} else field[3]
		else
			entry[name] = value
		end
	end
	local was = util.given(panel[`{of}_was`])
	if section ~= "levels" then
		-- Items are objects of the game, whose ids have dashes.
		local id = util.id_of(entry.name or "", of)
		entry.id = was or if section == "items" then id else (string.gsub(id, "-", "_"))
		if section == "skills" then
			local tree = panel[`{of}_tree`]
			entry.tree = if type(tree) == "table" then tree.value else tree
		end
	end
	return entry, was
end

--- One of the lists a form holds: its rows, and what adds one to it.
Forms.ROWS = { skills = "gives", buffs = "gives", items = "gives", loot = "drops", classes = "stats" }

--- Adds the row a form's line says, in place of the row that was
--- opened to change. Answers what is missing, or nil.
function Forms.add_row(panel, B, section: string): string?
	local of = Forms.PREFIX[section]
	local list = panel[`{of}_{Forms.ROWS[section]}`] or {}
	local what = panel[`{of}_row_what`]
	what = if type(what) == "table" then what.value else what
	if not util.given(what) then
		return "Pick what to add first."
	end
	local kind, id = string.match(what, "^(%l+):(.+)$")
	if not kind then
		return "Pick what to add from the list."
	end
	local row
	local at = row_open(panel, of)
	if section == "classes" then
		local start = number_in(panel[`{of}_row_start`], "Starts with")
		local grows = number_in(panel[`{of}_row_grows`], "Each level adds")
		if not start and not grows then
			return "Say what it starts with, what each level adds, or both."
		end
		row = Forms.amount_row(B, id, start, grows)
		-- A stat has one row.
		for place, one in list do
			if one.stat == id then
				at = place
			end
		end
	elseif section == "loot" then
		local rarity = panel[`{of}_row_rarity`]
		row = Forms.drop_row(B, {
			item = if kind == "item" then id else nil,
			table = if kind == "table" then id else nil,
			from = panel[`{of}_row_from`],
			to = panel[`{of}_row_to`],
			weight = panel[`{of}_row_weight`],
			needs_level = panel[`{of}_row_level`],
			rarity = if type(rarity) == "table" then rarity.value else rarity,
		}, panel[`{of}_row_always`] == true)
	else
		local change = panel[`{of}_row_change`]
		if change == nil or change == EMPTY.change or kind == "stat" then
			change = ""
		end
		local add, by = panel[`{of}_row_add`] or 0, panel[`{of}_row_percent`] or 0
		if add == 0 and by == 0 and (kind == "stat" or change ~= "") then
			return "Say how much: points, percent or both."
		end
		row = Forms.gives_row(B, {
			stat = if kind == "stat" then id else nil,
			ability = if kind == "ability" then id else nil,
			change = change,
			add = add,
			percent = by,
		})
	end
	if at and list[at] then
		list[at] = row
	else
		table.insert(list, row)
	end
	panel[`{of}_{Forms.ROWS[section]}`] = if section == "loot" then Forms.chances(list, panel.loot_nothing or 0) else list
	Forms.clear_line(panel, section)
	return nil
end

local function same_row(a, b): boolean
	for key, value in a do
		if type(value) ~= "table" and b[key] ~= value then
			return false
		end
	end
	return true
end

--- Which of a form's rows a table's button was pressed on.
function Forms.row_at(panel, section: string, row): number?
	for at, one in panel[Forms.key(section, Forms.ROWS[section])] or {} do
		if same_row(one, row) then
			return at
		end
	end
	return nil
end

--- Takes a row out of a form's list.
function Forms.drop(panel, section: string, at: number)
	local key = Forms.key(section, Forms.ROWS[section])
	table.remove(panel[key], at)
	if section == "loot" then
		Forms.chances(panel[key], panel.loot_nothing or 0)
	end
	-- The row on the line may be the one that went, or have moved up.
	if row_open(panel, Forms.PREFIX[section]) then
		Forms.clear_line(panel, section)
	end
end

--- Puts a row back in the line that adds one, to change it.
function Forms.open_row(panel, B, section: string, at: number)
	local of = Forms.PREFIX[section]
	local row = panel[Forms.key(section, Forms.ROWS[section])][at]
	local function what(kind, list, id)
		panel[`{of}_row_what`] = { value = `{kind}:{id}`, label = name_of(B, list, id) }
	end
	panel[`{of}_row_do`] = string.format(CHANGE, at)
	if section == "classes" then
		what("stat", "stats", row.stat)
		panel[`{of}_row_start`] = if row.own_start then tostring(row.start) else nil
		panel[`{of}_row_grows`] = if row.own_growth then tostring(row.each_level) else nil
	elseif section == "loot" then
		if row.table ~= "" then
			what("table", "loot", row.table)
		else
			what("item", "items", row.item)
		end
		panel[`{of}_row_from`], panel[`{of}_row_to`] = row.from, math.max(row.from, row.to)
		panel[`{of}_row_weight`], panel[`{of}_row_level`] = row.weight, row.needs_level
		panel[`{of}_row_rarity`] = if row.rarity ~= "" then picked(B, "rarities", row.rarity) else nil
		panel[`{of}_row_always`] = row.always
	else
		if row.stat ~= "" then
			what("stat", "stats", row.stat)
		else
			what("ability", "abilities", row.ability)
			panel[`{of}_row_change`] = if row.change == "" then EMPTY.change else row.change
		end
		panel[`{of}_row_add`], panel[`{of}_row_percent`] = row.add, row.percent
	end
end

return Forms
