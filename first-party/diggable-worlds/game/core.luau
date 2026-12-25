-- The rules of digging, for any game in any engine: what each kind of
-- ground gives and how hard it is, the tools and the bags, how a bite of
-- ground becomes ore in a bag and ore becomes money, and what lies under
-- the land. The game's parts and the Studio's tools read a game's rules
-- with this one file, so what the plugin's popup says is what a player
-- meets.
--
-- Nothing here calls an engine: every function takes text, numbers and
-- tables and gives them back, so the same rules can run in another engine
-- with a small layer of its own beside them. For Cashel that layer is
-- `digs.luau`.
--
-- Rules are written as lines a person can read and change:
--
--   Ground: hard 0.4; Rock: hard 2, gives Stone, worth 1;
--   Basalt: hard 3, tier 1, gives Coal 2, worth 6, ore, colour #2f3136
--
-- An entry is the grounds it is for, a colon, then what holds for them,
-- parted by commas. `all` is every ground with no entry of its own. A new
-- line parts two entries as a semicolon does.

local Core = {}

-- Every kind of ground there is, and the colour each has until a game gives
-- it its own. A ground's place here is its number, which saved games and
-- screens hold, so a new one goes at the end.
Core.GROUNDS = {
	{ "Grass", "#6a7f3f" },
	{ "LeafyGrass", "#73844a" },
	{ "Ground", "#665c3b" },
	{ "Mud", "#3a2e24" },
	{ "Sand", "#8f7e5f" },
	{ "Sandstone", "#895a47" },
	{ "Limestone", "#cead94" },
	{ "Rock", "#666c6f" },
	{ "Slate", "#3f7f6b" },
	{ "Basalt", "#1e1e25" },
	{ "Snow", "#c3c7da" },
	{ "Ice", "#81c2e0" },
	{ "Glacier", "#65b0ea" },
	{ "Salt", "#c6bdb5" },
	{ "CrackedLava", "#e89c4a" },
	{ "Brick", "#8a563e" },
	{ "Cobblestone", "#847b5a" },
	{ "Pavement", "#94948c" },
	{ "Concrete", "#7f663f" },
	{ "Asphalt", "#737b6b" },
	{ "WoodPlanks", "#8b6d4f" },
	{ "Water", "#0c545c" },
}

-- What a digger points at, as the number its state and the screens hold:
-- nothing it digs, ground it can dig, ground its tool is too weak for,
-- ground nothing digs, ground its bag has no room for, and ground out of
-- its reach.
Core.AIMS = { nothing = 0, ok = 1, hard = 2, never = 3, full = 4, far = 5 }

-- The most a game's rules hold: as many items as a bag has places for,
-- and as many tools and bags as a shop's page shows.
Core.MOST_ITEMS = 12
Core.MOST_TOOLS = 8
Core.MOST_BAGS = 8

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local function trim(text)
	return string.match(text, "^%s*(.*%S)") or ""
end
Core.trim = trim

-- A name with its case, spaces and marks taken out, to match two ways of
-- writing one: `Leafy grass` and `LeafyGrass`.
local function plain(name)
	return (string.gsub(string.lower(name), "[^%w]", ""))
end
Core.plain = plain

-- The grounds a list names, ready to look a word up in: each under its own
-- spelling and its plain one. Every reader below takes one of these.
function Core.names(list)
	local out = {}
	for _, name in list do
		out[name] = name
		out[plain(name)] = name
	end
	return out
end

-- Every ground of `Core.GROUNDS`, and each one's number.
local SPELT, NUMBERS = {}, {}
for i, look in Core.GROUNDS do
	SPELT[look[1]] = look[1]
	SPELT[plain(look[1])] = look[1]
	NUMBERS[look[1]] = i
end

-- A ground's name as `Core.GROUNDS` spells it, or as it came when it is
-- none of those.
local function spelt(name)
	return SPELT[name] or SPELT[plain(name)] or name
end
Core.spelt = spelt

-- A ground's name as a person says it: `LeafyGrass` is `Leafy grass`.
function Core.said(name)
	local spaced = string.gsub(name, "(%l)(%u)", function(a, b)
		return a .. " " .. string.lower(b)
	end)
	return spaced
end

-- A number written short: no more than three places, and no trailing noughts.
local function short(n)
	if n == math.floor(n) and math.abs(n) < 1e9 then
		return string.format("%d", n)
	end
	local text = string.format("%.3f", n)
	return (string.gsub(string.gsub(text, "0+$", ""), "%.$", ""))
end
Core.short = short

local function entries(text)
	local out = {}
	for entry in string.gmatch(text or "", "[^;\n]+") do
		-- Rules at hand (below) keep words apart with marks nobody types.
		if string.find(entry, "%c") then
			entry = string.gsub(entry, "%c", " ")
		end
		entry = trim(entry)
		if entry ~= "" then
			table.insert(out, entry)
		end
	end
	return out
end

local function parts(text)
	local out = {}
	for part in string.gmatch(text, "[^,]+") do
		part = trim(part)
		if part ~= "" then
			table.insert(out, part)
		end
	end
	return out
end

local function words(text)
	local out = {}
	for word in string.gmatch(text, "%S+") do
		table.insert(out, word)
	end
	return out
end

-- A number from `low` to `high`, with or without the `m` of metres.
local function number(word, low, high)
	local n = word and tonumber(word) or word and tonumber((string.gsub(word, "[mM]$", "")))
	if n == nil or n ~= n or n < low or n > high then
		return nil
	end
	return n
end

-- The grounds `text` names, each as `names` spells it. Words that name a
-- ground together, such as `Leafy grass`, are that one ground. With no
-- `names`, every word is a ground. Nil and the word that names none.
local function grounds(text, names)
	if names and names[text] then
		return { names[text] }
	end
	local all = words((string.gsub(text, ",", " ")))
	if names == nil then
		return all
	end
	local out, at = {}, 1
	while at <= #all do
		-- The kit writes a ground as one word, so most need no joining.
		local found = names[all[at]]
		if found and (at == #all or names[all[at + 1]]) then
			at += 1
		else
			found = nil
			for to = math.min(#all, at + 2), at, -1 do
				found = names[plain(table.concat(all, " ", at, to))]
				if found then
					at = to + 1
					break
				end
			end
		end
		if not found then
			return nil, all[at]
		end
		table.insert(out, found)
	end
	return out
end

local function listed(names)
	return table.concat(names, " ")
end

-- Names as a sentence says them: "Coal, Iron ore and Gold ore".
local function spoken(names)
	local said = {}
	for n, name in names do
		said[n] = Core.said(name)
	end
	local last = table.remove(said)
	return if #said > 0 then `{table.concat(said, ", ")} and {last}` else last or ""
end

---------------------------------------------------------------------------
-- What each ground is
---------------------------------------------------------------------------

-- What a ground with no rule of its own goes by.
local function plain_ground(name)
	return { name = name, hard = 1, never = false, tier = 0, per = 1, worth = 0, ore = false }
end

-- What each word of a ground's entry sets. Each gives the words that say
-- what it should have been, or nothing.
local GROUND = {
	hard = function(rule, value)
		if value == "never" then
			rule.never = true
			return nil
		end
		local n = number(value, 0, 600)
		if n == nil then
			return "say how many seconds a bite takes with a tool of power 1, such as \"hard 2\", or \"hard never\""
		end
		rule.hard, rule.never = n, false
		return nil
	end,
	never = function(rule, value)
		if value ~= "" then
			return "stand alone, for a ground nobody can dig"
		end
		rule.never = true
		return nil
	end,
	tier = function(rule, value)
		local n = number(value, 0, 20)
		if n == nil or n ~= math.floor(n) then
			return "say the lowest tool that digs it, such as \"tier 1\""
		end
		rule.tier = n
		return nil
	end,
	gives = function(rule, value)
		local name, amount = string.match(value, "^(.-)%s+([%d%.]+)$")
		name = name or value
		local per = amount and number(amount, 0.01, 1000) or 1
		if name == "" or per == nil then
			return "name what a player gets and how many for each cubic metre, such as \"gives Coal 2\""
		end
		rule.gives, rule.per = name, per
		return nil
	end,
	worth = function(rule, value)
		local n = number(value, 0, 1e6)
		if n == nil then
			return "say what one of them sells for, such as \"worth 6\""
		end
		rule.worth = n
		return nil
	end,
	called = function(rule, value)
		if value == "" then
			return "say what players see it called, such as \"called Coal seam\""
		end
		rule.called = value
		return nil
	end,
	colour = function(rule, value)
		if not string.match(value, "^#%x%x%x%x%x%x$") then
			return "be a colour such as \"colour #2f3136\""
		end
		rule.colour = string.lower(value)
		return nil
	end,
	ore = function(rule, value)
		if value ~= "" then
			return "stand alone"
		end
		rule.ore = true
		return nil
	end,
}
local GROUND_WORDS = "hard, tier, gives, worth, called, colour and ore"

-- Fills `row` with the parts of an entry after its colon. `said` turns its
-- name into the words a problem calls it by.
local function fill(row, settings, takes, takes_words, problems, said)
	for key, value in string.gmatch(settings, "([^%s,]+)%s*([^,]*)") do
		if string.byte(value, -1) == 32 then
			value = trim(value)
		end
		local set = takes[key] or takes[string.lower(key)]
		local should = set and set(row, value)
		if set == nil then
			table.insert(problems, `{said(row.name)} has "{trim(`{key} {value}`)}", which isn't one of {takes_words}, so it is left out`)
		elseif should then
			table.insert(problems, `{said(row.name)} has "{trim(`{key} {value}`)}", which should {should}, so it is left out`)
		end
	end
end

-- Reads what each ground is: `rules.rows`, in the order written, where
-- each ground's row is, by its name, in `rules.by`, and `rules.rest`, what
-- every other ground goes by, which `rules.all` says the words set.
-- `names` are the grounds the engine has, as `Core.names` gives them. With
-- a `place` it reads only the ground there among each entry's, and
-- `rules.more` says whether an entry names any past it. The second answer is
-- what couldn't be read, in words.
function Core.read_ground(text, names, place)
	local rules = { rows = {}, by = {}, rest = plain_ground("all") }
	local problems = {}
	for _, entry in entries(text) do
		local named, settings = string.match(entry, "^([^:]*):(.*)$")
		if named == nil then
			named, settings = entry, ""
		end
		if string.find(named, "^%W*[aA][lL][lL]%W*$") then
			fill(rules.rest, settings, GROUND, GROUND_WORDS, problems, Core.said)
			rules.all = true
			continue
		end
		local list, wrong = grounds(named, names)
		if list == nil or #list == 0 then
			table.insert(problems, `"{trim(named)}" has {if wrong then `"{wrong}", which is no kind of ground` else "no ground before its colon"}, so that entry is left out`)
			continue
		end
		if place then
			rules.more = rules.more or #list > place
			list = { list[place] }
			if #list == 0 then
				continue
			end
		end
		local first = plain_ground(list[1])
		fill(first, settings, GROUND, GROUND_WORDS, problems, Core.said)
		for i, name in list do
			if rules.by[name] then
				table.insert(problems, `{Core.said(name)} is there twice, so the second is left out`)
			else
				local row = if i == 1 then first else table.clone(first)
				row.name = name
				table.insert(rules.rows, row)
				rules.by[name] = #rules.rows
			end
		end
	end
	return rules, problems
end

-- What holds for the ground called `name`.
function Core.rule(rules, name)
	local at = rules.by[name] or rules.by[spelt(name)]
	return at and rules.rows[at] or rules.rest
end

-- The colour a ground has until a game gives it its own, or nil.
function Core.colour(name)
	local look = Core.GROUNDS[NUMBERS[spelt(name)]]
	return look and look[2]
end

-- A ground's number, or 0 for a name that is none.
function Core.number_of(name)
	return NUMBERS[spelt(name)] or 0
end

-- The ground with that number, or nil.
function Core.ground_of(number)
	local look = Core.GROUNDS[number]
	return look and look[1]
end

-- What players see a ground called: its own words, what an ore gives, or
-- its plain name.
function Core.label(rules, name)
	local rule = Core.rule(rules, name)
	return rule.called or (rule.ore and rule.gives) or Core.said(name)
end

-- One ground's rule as its entry's words after the colon.
local function ground_words(rule)
	local out = { `hard {if rule.never then "never" else short(rule.hard)}` }
	if rule.tier > 0 then
		table.insert(out, `tier {short(rule.tier)}`)
	end
	if rule.gives then
		table.insert(out, `gives {rule.gives}{if rule.per ~= 1 then " " .. short(rule.per) else ""}`)
	end
	if rule.worth > 0 then
		table.insert(out, `worth {short(rule.worth)}`)
	end
	if rule.called then
		table.insert(out, `called {rule.called}`)
	end
	if rule.ore then
		table.insert(out, "ore")
	end
	if rule.colour then
		table.insert(out, `colour {rule.colour}`)
	end
	return table.concat(out, ", ")
end

function Core.write_ground(rules)
	local out, named, before = {}, {}, nil
	-- Grounds next to each other with the same rule share one entry, as a
	-- person writes them.
	local function finish()
		if before then
			table.insert(out, `{listed(named)}: {before}`)
		end
		named, before = {}, nil
	end
	for _, row in rules.rows do
		local said = ground_words(row)
		if said ~= before then
			finish()
			before = said
		end
		table.insert(named, row.name)
	end
	finish()
	local rest = ground_words(rules.rest)
	if rest ~= "hard 1" then
		table.insert(out, `all: {rest}`)
	end
	return table.concat(out, "; ")
end

-- The things a player can carry, in the order the rules first give them:
-- each with what it sells for, its colour and the ground it comes from.
-- Its place in the list is its place in every bag. Things past the most a
-- bag has places for are left out, and the second answer counts them.
function Core.items(rules)
	local out, by, past = {}, {}, 0
	local function add(row)
		local gives = row.gives and plain(row.gives)
		if gives and not by[gives] then
			by[gives] = true
			if #out < Core.MOST_ITEMS then
				table.insert(out, { name = row.gives, worth = row.worth, colour = row.colour, from = row.name, ore = row.ore })
			else
				past += 1
			end
		end
	end
	for _, row in rules.rows do
		add(row)
	end
	add(rules.rest)
	return out, past
end

-- Where the thing called `name` lies in every bag, or nil.
function Core.place(items, name)
	for i, item in items do
		if item.name == name then
			return i
		end
	end
	local want = plain(name)
	for i, item in items do
		if plain(item.name) == want then
			return i
		end
	end
	return nil
end

-- The grounds a detector looks for: every ore, or the ones `only` names
-- by their ground or by what they give.
function Core.ores(rules, only)
	local wanted
	for _, part in parts(only or "") do
		wanted = wanted or {}
		wanted[plain(part)] = true
	end
	local out = {}
	for _, row in rules.rows do
		local take = row.ore
		if wanted then
			take = wanted[plain(row.name)] or (row.gives ~= nil and wanted[plain(row.gives)]) or false
		end
		if take then
			table.insert(out, row.name)
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Tools and bags
---------------------------------------------------------------------------

local SHAPES = { ball = true, block = true, cylinder = true }

local function sets(key, low, high, should, whole)
	return function(row, value)
		local n = number(value, low, high)
		if n == nil or (whole and n ~= math.floor(n)) then
			return should
		end
		row[key] = n
		return nil
	end
end

local TOOL = {
	power = sets("power", 0.05, 1000, "say how many times faster than a tool of power 1 it digs, such as \"power 2\""),
	bite = sets("bite", 0.1, 16, "say how far its bite reaches each way in metres, such as \"bite 0.9\""),
	reach = sets("reach", 0.2, 200, "say how far away it digs in metres, such as \"reach 4\""),
	tier = sets("tier", 0, 20, "say the hardest ground it digs, such as \"tier 1\"", true),
	price = sets("price", 0, 1e9, "say what it costs, such as \"price 60\""),
	shape = function(row, value)
		if not SHAPES[value] then
			return "be \"shape ball\", \"shape block\" or \"shape cylinder\""
		end
		row.shape = value
		return nil
	end,
}
local TOOL_WORDS = "power, bite, reach, tier, price and shape"

local BAG = {
	room = sets("room", 1, 1e6, "say how much it holds, such as \"room 40\""),
	price = TOOL.price,
}

local function read_rows(text, takes, takes_words, start, most, what)
	local out, problems = {}, {}
	for _, entry in entries(text) do
		local name, settings = string.match(entry, "^([^:]*):(.*)$")
		if name == nil then
			name, settings = entry, ""
		end
		name = trim(name)
		if name == "" then
			table.insert(problems, `"{entry}" has no name before its colon, so it is left out`)
		elseif #out >= most then
			table.insert(problems, `A game has at most {most} {what}, so {name} is left out`)
		else
			local row = table.clone(start)
			row.name = name
			fill(row, settings, takes, takes_words, problems, trim)
			table.insert(out, row)
		end
	end
	return out, problems
end

-- The tools a player goes up through, first to last.
function Core.read_tools(text)
	local start = { power = 1, bite = 0.9, reach = 3.5, tier = 0, price = 0, shape = "ball" }
	return read_rows(text, TOOL, TOOL_WORDS, start, Core.MOST_TOOLS, "tools")
end

-- A digger's own tool, written with a name of its own ("Drill: power 6")
-- or without one ("power 6, bite 1.6"), as `Core.read_tools` gives tools.
function Core.read_own_tool(text)
	local named = string.find(text, ":", 1, true) ~= nil
	return Core.read_tools(if named then text else `Own tool: {text}`)
end

-- The tool at `place` in a game's tools, read without the rest of them: the
-- last when there are fewer, or nil when there are none.
function Core.tool_at(text, place)
	local at, left, found = 1, place, nil
	while at and left > 0 do
		local entry
		entry, at = Core.next_entries(text, at, 1)
		-- Only one with a name before its colon is a tool.
		if string.find(entry, "^%s*[^%s:;]") then
			found, left = entry, left - 1
		end
	end
	return found and Core.read_tools(found)[1]
end

function Core.write_tools(tools)
	local out = {}
	for _, tool in tools do
		local said = { `power {short(tool.power)}`, `bite {short(tool.bite)}`, `reach {short(tool.reach)}` }
		if tool.tier > 0 then
			table.insert(said, `tier {short(tool.tier)}`)
		end
		if tool.price > 0 then
			table.insert(said, `price {short(tool.price)}`)
		end
		if tool.shape ~= "ball" then
			table.insert(said, `shape {tool.shape}`)
		end
		table.insert(out, `{tool.name}: {table.concat(said, ", ")}`)
	end
	return table.concat(out, "; ")
end

-- The bags a player goes up through, first to last.
function Core.read_bags(text)
	return read_rows(text, BAG, "room and price", { room = 30, price = 0 }, Core.MOST_BAGS, "bags")
end

function Core.write_bags(bags)
	local out = {}
	for _, bag in bags do
		table.insert(out, `{bag.name}: room {short(bag.room)}{if bag.price > 0 then ", price " .. short(bag.price) else ""}`)
	end
	return table.concat(out, "; ")
end

---------------------------------------------------------------------------
-- Rules at hand
---------------------------------------------------------------------------

-- What a game asks for many times a second is worked out once and kept as
-- short texts on a sheet, so each question reads only the few words that
-- answer it. A sheet is two functions: `get(name)` answers the text kept
-- under a name, or nil, and `set(name, text)` keeps one, or drops it when
-- there is none. An engine keeps them wherever a game's memory is.
--
-- It has `rule.<ground>`, what a dig asks of a ground; `gives.<ground>`,
-- what a cubic metre of it puts in a bag, empty for nothing; both of them
-- for `all`, which every other ground goes by; `items`, a line for each
-- thing a player can carry; `ores`, the grounds that are ores;
-- `leaves.<tier>`, what a bite of a tool of that tier leaves standing, up to
-- the `top` tier any ground asks for; and `grounds`, a few words of each
-- ground, which those are worked out from.
local function flag(yes)
	return if yes then "1" else ""
end

local function word_or_nil(word)
	return if word ~= "" then word else nil
end

-- The next `most` entries of a game's words, from the place `at` in them,
-- and where the one after those starts. Past the last there are no words
-- and no next place. A page of rules is more than a game can read in one go.
function Core.next_entries(text, at, most)
	if at > #text then
		return "", nil
	end
	local to = at
	for _ = 1, most do
		-- Two plain looks are far quicker than one for either mark.
		local stop = string.find(text, ";", to, true) or #text
		to = math.min(stop, string.find(text, "\n", to, true) or stop) + 1
	end
	return string.sub(text, at, to - 1), to
end

-- A name short enough to keep things under. One that is cut short ends in
-- a number made of all of it, so no two come out alike.
local SHORT = 24

function Core.short_name(name)
	if #name <= SHORT then
		return name
	end
	local sum = 7
	for i = 1, #name do
		sum = (sum * 31 + string.byte(name, i)) % 4294967291
	end
	return string.format("%s~%08x", string.sub(name, 1, SHORT - 9), sum)
end

-- One line of a text by its place, or its last when it has fewer.
function Core.line(text, place)
	local from, to = 1, string.find(text, "\n", 1, true)
	for _ = 2, place do
		if to == nil then
			break
		end
		from, to = to + 1, string.find(text, "\n", to + 1, true)
	end
	return string.sub(text, from, (to or #text + 1) - 1)
end

-- The line of a text that starts with `name`, as the parts after it. Such
-- a text has a line break before every line.
local function named_line(text, name)
	local _, at = string.find(text, `\n{name}\t`, 1, true)
	return at and string.split(string.sub(text, at + 1, (string.find(text, "\n", at, true) or #text + 1) - 1), "\t")
end

local function rule_line(row)
	return `{if row.never then "-" else row.tier}\t{row.hard}\t{flag(row.gives)}\t{row.colour or ""}`
end

-- What a ground gives, with the place of it in every bag: a new one when
-- nothing before gave the same. Nothing when bags have no place left.
local function gives_line(sheet, row)
	local gives = row.gives and plain(row.gives)
	if gives == nil then
		return ""
	end
	local items = sheet.get("items") or ""
	local at = named_line(items, gives)
	if at == nil then
		local place = #string.split(items, "\n")
		if place > Core.MOST_ITEMS then
			return ""
		end
		at = { tostring(place), row.gives, tostring(row.worth), row.name, flag(row.ore), row.colour or "" }
		sheet.set("items", `{items}\n{gives}\t{table.concat(at, "\t")}`)
	end
	return `{row.per}\t{at[1]}\t{at[3]}\t{at[5]}\t{at[2]}`
end

-- A sheet that lasts only as long as whoever holds it.
function Core.new_sheet()
	local kept = {}
	return {
		get = function(name)
			return kept[name]
		end,
		set = function(name, text)
			kept[name] = text
		end,
	}
end

-- Clears a sheet, for some words to be read onto it with `add_to_sheet`,
-- as few at a time as a game likes, and then `finish_sheet`.
function Core.start_sheet(sheet)
	for name in string.gmatch(sheet.get("grounds") or "", "(%S+)[^;]*;") do
		sheet.set(`rule.{name}`, nil)
		sheet.set(`gives.{name}`, nil)
	end
	for tier = 0, tonumber(sheet.get("top")) or -1 do
		sheet.set(`leaves.{tier}`, nil)
	end
	for _, name in { "grounds", "items", "ores", "top", "gives.all" } do
		sheet.set(name, nil)
	end
	sheet.set("rule.all", rule_line(plain_ground("all")))
end

-- Adds some entries of a game's words for its ground, read as
-- `Core.read_ground` reads them: all the grounds they name, or only the one
-- at `place` among them. Says whether they name any past that.
function Core.add_to_sheet(sheet, text, names, place)
	local rules = Core.read_ground(text, names, place)
	local listed = sheet.get("grounds") or ""
	for _, row in rules.rows do
		if sheet.get(`rule.{row.name}`) == nil then
			sheet.set(`rule.{row.name}`, rule_line(row))
			sheet.set(`gives.{row.name}`, gives_line(sheet, row))
			listed ..= `{row.name} {if row.never then "-" else row.tier} {flag(row.ore)} {if row.gives then plain(row.gives) else ""};`
		end
	end
	sheet.set("grounds", listed)
	if rules.all then
		-- What it gives comes after every ground's own, so it waits as words.
		sheet.set("rule.all", rule_line(rules.rest))
		sheet.set("gives.all", ground_words(rules.rest))
	end
	return rules.more == true
end

-- Finishes a sheet all the words are on, a `step` at a time from 0, or all
-- of them at once without one: what every other ground gives and which
-- grounds are ores, then for each tier of tool what its bite leaves
-- standing, of all the engine's `grounds`. Says whether steps are left.
function Core.finish_sheet(sheet, grounds, step)
	if step == nil then
		local at = 0
		while Core.finish_sheet(sheet, grounds, at) do
			at += 1
		end
		return false
	end
	local rest = string.split(sheet.get("rule.all"), "\t")[1]
	local lines = string.split(sheet.get("grounds") or "", ";")
	if step == 0 then
		local words = sheet.get("gives.all")
		if words then
			sheet.set("gives.all", gives_line(sheet, Core.read_ground(`all: {words}`).rest))
		end
		local top, ores = tonumber(rest) or 0, {}
		for _, line in lines do
			local at = string.split(line, " ")
			if at[2] then
				top = math.max(top, tonumber(at[2]) or 0)
				if at[3] ~= "" then
					table.insert(ores, at[1])
				end
			end
		end
		sheet.set("ores", table.concat(ores, ", "))
		sheet.set("top", tostring(top))
		return true
	end
	-- What no ground asks more than is dug by every tool past it alike.
	local tier = step - 1
	local out, listed = {}, {}
	for _, line in lines do
		local at = string.split(line, " ")
		if at[2] then
			listed[at[1]] = true
			if (tonumber(at[2]) or math.huge) > tier then
				table.insert(out, at[1])
			end
		end
	end
	if (tonumber(rest) or math.huge) > tier then
		for _, name in grounds do
			if not listed[name] then
				table.insert(out, name)
			end
		end
	end
	sheet.set(`leaves.{tier}`, table.concat(out, ", "))
	return tier < (tonumber(sheet.get("top")) or 0)
end

-- What a dig asks of one ground: its `tier`, whether it is `never` dug,
-- how `hard` it is, whether it `gives` anything and its `colour`.
function Core.sheet_rule(sheet, name)
	local at = string.split(sheet.get(`rule.{spelt(name)}`) or sheet.get("rule.all"), "\t")
	return {
		tier = tonumber(at[1]) or 0,
		never = at[1] == "-",
		hard = tonumber(at[2]),
		gives = at[3] == "1",
		colour = word_or_nil(at[4]),
	}
end

-- What a cubic metre of one ground puts in a bag: the item's `place` in
-- every bag, `per`, how many of it, its `name`, its `worth` and whether it
-- is an `ore`. Nil for a ground that gives nothing.
function Core.sheet_gives(sheet, name)
	local line = sheet.get(`gives.{spelt(name)}`) or sheet.get("gives.all") or ""
	if line == "" then
		return nil
	end
	local at = string.split(line, "\t")
	return {
		per = tonumber(at[1]),
		place = tonumber(at[2]),
		worth = tonumber(at[3]),
		ore = at[4] == "1",
		name = at[5],
	}
end

local function item_of(at)
	return {
		place = tonumber(at[1]),
		name = at[2],
		worth = tonumber(at[3]),
		from = at[4],
		ore = at[5] == "1",
		colour = word_or_nil(at[6]),
	}
end

-- One of the things a player can carry, by its name, with its `place` in
-- every bag, or nil.
function Core.sheet_item(sheet, name)
	local at = named_line(sheet.get("items") or "", plain(name))
	return at and item_of(at)
end

-- What a player can carry, each thing at its place in every bag: all of
-- it, or only what a bag with these `counts` holds some of.
function Core.sheet_items(sheet, counts)
	local out = {}
	for i, line in string.split(sheet.get("items") or "", "\n") do
		-- The text starts with a line break, so the first line is empty.
		local place = i - 1
		if place > 0 and (counts == nil or counts[place] > 0) then
			local at = string.split(line, "\t")
			table.remove(at, 1)
			out[place] = item_of(at)
		end
	end
	return out
end

-- A ground to put back something that came from the ground `from`. What
-- comes from every ground with no rule of its own goes back as one of those.
function Core.sheet_ground(sheet, from, grounds)
	if from ~= "all" then
		return from
	end
	for _, list in { { "Rock", "Ground" }, grounds } do
		for _, name in list do
			if sheet.get(`rule.{name}`) == nil then
				return name
			end
		end
	end
	return "Rock"
end

-- The grounds a tool's bite leaves standing, with commas between them.
function Core.sheet_leaves(sheet, tool)
	local tier = math.min(math.floor(tool.tier), tonumber(sheet.get("top")) or 0)
	return sheet.get(`leaves.{tier}`) or ""
end

-- `Core.ores` of its rules, with commas between them.
function Core.sheet_ores(sheet, only)
	if not string.find(only or "", "[^%s,]") then
		return sheet.get("ores") or ""
	end
	local wanted = {}
	for _, part in parts(only) do
		wanted[spelt(part)] = true
		wanted[plain(part)] = true
	end
	local out = {}
	for _, line in string.split(sheet.get("grounds") or "", ";") do
		local at = string.split(line, " ")
		if wanted[at[1]] or (at[4] and wanted[at[4]]) then
			table.insert(out, at[1])
		end
	end
	return table.concat(out, ", ")
end

function Core.tool_lines(tools)
	local out = {}
	for _, tool in tools do
		table.insert(out, table.concat({ tool.name, tool.power, tool.bite, tool.reach, tool.tier, tool.price, tool.shape }, "\t"))
	end
	return table.concat(out, "\n")
end

function Core.line_tool(from)
	local at = string.split(from, "\t")
	return {
		name = at[1],
		power = tonumber(at[2]),
		bite = tonumber(at[3]),
		reach = tonumber(at[4]),
		tier = tonumber(at[5]),
		price = tonumber(at[6]),
		shape = at[7],
	}
end

function Core.bag_lines(bags)
	local out = {}
	for _, bag in bags do
		table.insert(out, table.concat({ bag.name, bag.room, bag.price }, "\t"))
	end
	return table.concat(out, "\n")
end

function Core.line_bag(from)
	local at = string.split(from, "\t")
	return { name = at[1], room = tonumber(at[2]), price = tonumber(at[3]) }
end

-- The bands of ground under one place, and the veins that may run there.
function Core.band_lines(bands)
	local out = {}
	for _, band in bands do
		table.insert(out, table.concat({ band.ground, band.from, band.to or "" }, "\t"))
	end
	return table.concat(out, "\n")
end

function Core.lines_bands(lines)
	local out = {}
	for i, from in string.split(lines, "\n") do
		local at = string.split(from, "\t")
		out[i] = { ground = at[1], from = tonumber(at[2]), to = tonumber(at[3]) }
	end
	return out
end

function Core.vein_lines(veins)
	local out = {}
	for _, vein in veins do
		table.insert(out, table.concat({
			vein.ground, vein.share[1], vein.share[2], vein.size, vein.from, vein.to or "", vein.shape,
			if vein.within then table.concat(vein.within, " ") else "",
		}, "\t"))
	end
	return table.concat(out, "\n")
end

-- The veins of such lines that may run between two depths, or all of them.
-- Each knows its `place` among them all, which a mine's cells go by. Starts
-- at the line `first` and stops when there are more than `most`, saying
-- which line to go on from.
function Core.lines_veins(lines, high, low, first, most)
	local out = {}
	for i, from in string.split(lines, "\n") do
		if first and i < first then
			continue
		end
		local at = string.split(from, "\t")
		local starts, ends = tonumber(at[5]), tonumber(at[6])
		if starts and (high == nil or (starts <= low and (ends or low) >= high)) then
			if #out == most then
				return out, i
			end
			table.insert(out, {
				place = i,
				ground = at[1],
				share = { tonumber(at[2]), tonumber(at[3]) },
				size = tonumber(at[4]),
				from = starts,
				to = ends,
				shape = at[7],
				within = if at[8] ~= "" then string.split(at[8], " ") else nil,
			})
		end
	end
	return out
end

---------------------------------------------------------------------------
-- A dig
---------------------------------------------------------------------------

-- Whether `tool` can dig ground that goes by `rule`: `ok`, `never` for
-- ground nothing digs, or `hard` for ground that needs a better tool.
function Core.can(rule, tool)
	if rule.never then
		return "never"
	elseif rule.tier > tool.tier then
		return "hard"
	end
	return "ok"
end

-- How many seconds one bite of it takes, or nil when the tool can't.
function Core.seconds(rule, tool)
	if Core.can(rule, tool) ~= "ok" then
		return nil
	end
	return rule.hard / math.max(tool.power, 0.001)
end

-- How far a bite has got, from 0 to 1, after `dt` more seconds of digging,
-- and whether that finishes it.
function Core.further(progress, dt, seconds)
	if seconds <= dt then
		return 0, true
	end
	local now = progress + dt / seconds
	if now >= 1 then
		return 0, true
	end
	return now, false
end

-- The twelve ways out from a crater's middle, as far apart as they go.
local OUTWARD = {}
for _, a in { 0.5257, -0.5257 } do
	for _, b in { 0.8507, -0.8507 } do
		table.insert(OUTWARD, { 0, a, b })
		table.insert(OUTWARD, { a, b, 0 })
		table.insert(OUTWARD, { b, 0, a })
	end
end

-- The balls a blast's crater is dug as, from its middle outward, in shells
-- of `many` balls of radius `ball` whose middles all lie `far` from the
-- blast's. One ball is enough up to `most`. A crater up to about twice as
-- wide is one ball in the middle and twelve round it. A wider one has as
-- many shells of balls of `most` as leave no gap between them, up to
-- sixteen times as wide, which takes half a minute or more to dig. The last
-- number is how many balls that is in all.
function Core.crater(radius, most)
	radius = math.min(radius, most * 16)
	if radius <= most then
		return { { many = 1, far = 0, ball = radius } }, 1
	end
	if radius * 0.45 <= most then
		local ball = math.max(radius * 0.45, math.min(most, radius * 0.7))
		return { { many = 1, far = 0, ball = ball }, { many = 12, far = radius - ball, ball = ball } }, 13
	end
	-- Two balls of a shell leave the deepest dent halfway between them, and
	-- the closer the balls, the shallower it is.
	local far = radius - most
	local apart = math.asin(most * 0.85 / far)
	local many = math.ceil((2.7 / apart) ^ 2)
	-- How far from the middle the shell leaves something for the next one in,
	-- which reaches past that by as deep as its own dents are.
	local inside = far * math.cos(apart) - most * 0.526
	if inside > most then
		inside += if inside * 0.6 <= most
			then inside * 0.33
			else most * 0.474 + (most * 0.85) ^ 2 / 2 / (inside - most * 0.526)
	end
	local shells, all = Core.crater(inside, most)
	table.insert(shells, { many = many, far = far, ball = most })
	return shells, all + many
end

-- The ball at `at` of a crater's shells: its middle from the blast's and its
-- radius, or nil past the last. The balls of a shell wind round it from its
-- top to its foot, each as far from its neighbours as the next.
function Core.crater_ball(shells, at)
	for _, shell in shells do
		if at <= shell.many then
			local way = OUTWARD[at]
			if shell.many ~= 12 then
				local up = if shell.many == 1 then 0 else 1 - (2 * at - 1) / shell.many
				local out, turn = math.sqrt(math.max(1 - up * up, 0)), at * 2.399963
				way = { math.cos(turn) * out, up, math.sin(turn) * out }
			end
			return { way[1] * shell.far, way[2] * shell.far, way[3] * shell.far, shell.ball }
		end
		at -= shell.many
	end
	return nil
end

-- How finely new land keeps its shape where nobody has said, in metres.
Core.DETAIL = 0.5

-- What digging a hole that reaches `reach` metres each way asks of one tick,
-- where land keeps its shape every `detail` metres. One tick has 1 to give
-- in a game of 120 ticks a second, and more in a slower one.
function Core.dig_cost(reach, detail)
	return 0.31 + 0.016 * (reach / detail + 1) ^ 3
end

-- How many digs one tick has room for, as `Core.dig_cost` counts them.
function Core.dig_room(rate)
	return math.max(120 / rate, 1)
end

-- How far a dig that asks `share` of all one tick has room for reaches each
-- way on land of that `detail`.
local function widest(share, detail, rate)
	return detail * (((Core.dig_room(rate) * share - 0.31) / 0.016) ^ (1 / 3) - 1)
end

-- The widest bite of a tool, which has its bag to fill in the same tick.
function Core.widest_bite(detail, rate)
	return widest(0.82, detail, rate)
end

-- The widest ball a blast digs in one go.
function Core.blast_ball(detail, rate)
	return widest(1, detail, rate)
end

-- A blast leaves one tick in so many to whoever else is digging.
Core.BLAST_RESTS = 4

-- How many cubic metres of a blast fly out as loose pieces, about half of
-- what one of 3 m digs in flat ground.
Core.BLAST_LOOSE = 30

-- How many seconds a blast of `radius` metres takes to dig its hole.
function Core.blast_seconds(radius, detail, rate)
	local _, balls = Core.crater(radius, Core.blast_ball(detail, rate))
	return balls / rate * Core.BLAST_RESTS / (Core.BLAST_RESTS - 1)
end

-- Cuts the cells from `a` to `b` where they cross into the next `chunk` of
-- them, and in halves until each part is no longer than `most`.
local function cut_cells(a, b, chunk, most, out)
	local border = (a // chunk + 1) * chunk
	if border <= b then
		cut_cells(a, border - 1, chunk, most, out)
		cut_cells(border, b, chunk, most, out)
	elseif b - a + 1 > most then
		local middle = (a + b) // 2
		cut_cells(a, middle, chunk, most, out)
		cut_cells(middle + 1, b, chunk, most, out)
	else
		table.insert(out, { a, b })
	end
	return out
end

-- The boxes of blocks one ball of a blast's crater digs in a world of
-- blocks. `ball` and the blast's middle are in blocks, and each box is its
-- lowest and highest x, y and z. No two share a block, none reaches over
-- the edge of a `chunk` of blocks, and none is wider than 4 or taller than
-- 8, so each is quick to dig.
function Core.ball_boxes(ball, x, y, z, chunk)
	local r = math.max(ball[4] - 0.5, 0)
	x, y, z = x + ball[1], y + ball[2], z + ball[3]
	local wide = cut_cells(math.floor(x - r), math.floor(x + r), chunk, 4, {})
	local tall = cut_cells(math.floor(y - r), math.floor(y + r), chunk, 8, {})
	local deep = cut_cells(math.floor(z - r), math.floor(z + r), chunk, 4, {})
	local out = {}
	for _, a in wide do
		for _, c in deep do
			for _, b in tall do
				table.insert(out, { a[1], b[1], c[1], a[2], b[2], c[2] })
			end
		end
	end
	return out
end

-- How many of `boxes`, from the one at `first`, to dig at once: as many as
-- `room` holds, where each takes `each` and one for a block. Always one,
-- while there is one.
function Core.boxes_at_once(boxes, first, room, each)
	local spent, count = 0, 0
	for i = first, #boxes do
		local box = boxes[i]
		spent += each + (box[4] - box[1] + 1) * (box[5] - box[2] + 1) * (box[6] - box[3] + 1)
		if count > 0 and spent > room then
			break
		end
		count += 1
	end
	return count
end

-- A box of blocks cut down until it holds none of the cells in `stay`, a
-- cut for each that still lies in it: always the cut that leaves the most,
-- and keeps the cell `from`. Nil when `from` itself must stay.
function Core.clear_box(box, from, stay)
	local left = table.clone(box)
	for _, cell in stay do
		if cell[1] >= left[1] and cell[1] <= left[4] and cell[2] >= left[2] and cell[2] <= left[5] and cell[3] >= left[3] and cell[3] <= left[6] then
			local best, most = nil, 0
			-- Up and down first, as the ground lies in layers.
			for _, axis in { 2, 1, 3 } do
				local side = cell[axis] - from[axis]
				if side ~= 0 then
					local keeps = if side > 0 then cell[axis] - left[axis] else left[axis + 3] - cell[axis]
					local share = keeps / (left[axis + 3] - left[axis] + 1)
					if share > most then
						best, most = axis, share
					end
				end
			end
			if best == nil then
				return nil
			elseif cell[best] > from[best] then
				left[best + 3] = cell[best] - 1
			else
				left[best] = cell[best] + 1
			end
		end
	end
	return left
end

-- What digging a box of blocks takes. `blocks` holds the number of each
-- block in it, 0 for none, by x, then y, then z; `grounds` says which
-- ground a number stands for, and `leaves` which grounds stay. Gives the
-- box to dig, cut down round the cell `from` so nothing that stays is in
-- it, and how many blocks of each ground that holds. Nil for nothing.
function Core.dig_box(box, from, blocks, grounds, leaves)
	local count, stay, free, n = {}, {}, nil, 0
	for x = box[1], box[4] do
		for y = box[2], box[5] do
			for z = box[3], box[6] do
				n += 1
				local block = blocks[n]
				if block ~= 0 then
					local ground = grounds[block] or "Ground"
					if leaves[ground] then
						table.insert(stay, { x, y, z })
					else
						count[ground] = (count[ground] or 0) + 1
						free = free or { x, y, z }
					end
				end
			end
		end
	end
	if free == nil then
		return nil
	elseif #stay == 0 then
		return box, count
	end
	-- One whose middle stays is dug round a block that can go.
	local left = Core.clear_box(box, from, stay) or Core.clear_box(box, free, stay)
	local tall, deep = box[5] - box[2] + 1, box[6] - box[3] + 1
	count = {}
	for x = left[1], left[4] do
		for y = left[2], left[5] do
			for z = left[3], left[6] do
				local block = blocks[((x - box[1]) * tall + y - box[2]) * deep + z - box[3] + 1]
				if block ~= 0 then
					local ground = grounds[block] or "Ground"
					count[ground] = (count[ground] or 0) + 1
				end
			end
		end
	end
	return left, count
end

local function hundredths(n)
	return math.floor(n * 100 + 0.5) / 100
end

-- What a bite puts in a bag. `dug` is cubic metres by ground, `room` how
-- much the bag still takes. Gives the items it comes to, each with its
-- `count`, the dearest first, then how many in all, and how many there was
-- no room for. The dearest goes in first, so a bag that is nearly full
-- keeps the gold and leaves the stone.
function Core.haul(sheet, dug, room)
	local names = {}
	for name in dug do
		table.insert(names, name)
	end
	table.sort(names)
	local out, by = {}, {}
	for _, name in names do
		local gives = Core.sheet_gives(sheet, name)
		if gives then
			local item = by[gives.place]
			if item == nil then
				item = gives
				item.count = 0
				by[item.place] = item
				table.insert(out, item)
			end
			item.count += dug[name] * gives.per
		end
	end
	table.sort(out, function(a, b)
		if a.worth ~= b.worth then
			return a.worth > b.worth
		end
		return a.place < b.place
	end)
	local took, left, lost = 0, math.max(room, 0), 0
	for _, item in out do
		local want = hundredths(item.count)
		item.count = math.min(want, hundredths(left))
		took += item.count
		left -= item.count
		lost += want - item.count
	end
	return out, hundredths(took), hundredths(lost)
end

-- What a bag's `counts` sell for, at `times` the price each is worth: the
-- whole coins they come to, and how much of each thing stays in the bag as it
-- falls short of another. The cheapest stays. A thing worth nothing goes with
-- the rest, so it never fills a bag for good.
function Core.sale(items, counts, times)
	local order, money = {}, 0
	for place, item in items do
		local worth = item.worth * (times or 1)
		if worth > 0 and (counts[place] or 0) > 0 then
			table.insert(order, { place = place, worth = worth, count = counts[place] })
			money += worth * counts[place]
		end
	end
	table.sort(order, function(a, b)
		if a.worth ~= b.worth then
			return a.worth < b.worth
		end
		return a.place < b.place
	end)
	-- A little over, as sums of hundredths fall just short of what they are.
	local paid = math.floor(money + 1e-6)
	local short, stays = money - paid, {}
	for _, one in order do
		if short * 100 < one.worth then
			break
		end
		local some = math.min(math.floor(short / one.worth * 100 + 1e-6) / 100, one.count)
		stays[one.place] = some
		short -= some * one.worth
	end
	return paid, stays
end

-- How many seconds a detector waits between two pings `distance` away of
-- the `reach` it hears: quick when it is close.
function Core.ping_every(distance, reach)
	local near = 1 - math.clamp(distance / math.max(reach, 0.1), 0, 1)
	return 1.4 - 1.25 * near
end

---------------------------------------------------------------------------
-- What lies under the land
---------------------------------------------------------------------------

-- Reads the layers under each ground: a list of stacks, each `{under =
-- {grounds} or nil for all the rest, top = {thick or to}, layers =
-- {{ground, thick or to}}, wavy}`. The last layer goes all the way down.
function Core.read_layers(text, names)
	local stacks, problems = {}, {}
	for _, entry in entries(text) do
		local stack = { layers = {} }
		local ended, wrong = false, nil
		for _, part in parts(entry) do
			local all = words(part)
			if string.lower(all[1]) == "wavy" then
				stack.wavy = number(all[2], 0, 10000)
				if stack.wavy == nil then
					table.insert(problems, `"{part}" should say how many metres its layers wander, such as "wavy 0.5"`)
				end
				continue
			end
			if ended then
				table.insert(problems, `"{part}" lies under a layer that already goes all the way down: give the one above it how thick it is`)
				continue
			end
			local bottom = {}
			if #all >= 3 and string.lower(all[#all - 1]) == "to" then
				bottom.to = number(all[#all], -10000, 10000)
				if bottom.to == nil then
					wrong = `"{part}" should end at a height in metres, such as "Sandstone to 12"`
					break
				end
				table.remove(all)
				table.remove(all)
			elseif #all >= 2 and tonumber((string.gsub(all[#all], "[mM]$", ""))) then
				bottom.thick = number(all[#all], 0, 10000)
				if bottom.thick == nil then
					wrong = `"{part}" should be from 0 to 10000 metres thick`
					break
				end
				table.remove(all)
			end
			local first = stack.top == nil
			local named = table.concat(all, " ")
			if first and plain(named) == "all" then
				stack.top = bottom
			else
				local list, not_one = grounds(named, names)
				if list == nil or #list == 0 or (not first and #list > 1) then
					wrong = `"{part}" should {if first then "name the ground its layers lie under, or \"all\"" else "name one ground"}{if not_one then `: "{not_one}" is no kind of ground` else ""}`
					break
				end
				if first then
					stack.top, stack.under = bottom, list
				else
					bottom.ground = list[1]
					table.insert(stack.layers, bottom)
				end
			end
			ended = bottom.thick == nil and bottom.to == nil
		end
		if wrong then
			table.insert(problems, wrong .. ", so that stack is left out")
		elseif stack.top then
			table.insert(stacks, stack)
		end
	end
	return stacks, problems
end

local function bottom_words(bottom)
	if bottom.to then
		return ` to {short(bottom.to)}`
	elseif bottom.thick then
		return ` {short(bottom.thick)}`
	end
	return ""
end

function Core.write_layers(stacks)
	local out = {}
	for _, stack in stacks do
		local said = { (if stack.under then listed(stack.under) else "all") .. bottom_words(stack.top) }
		for _, layer in stack.layers do
			table.insert(said, layer.ground .. bottom_words(layer))
		end
		if stack.wavy then
			table.insert(said, `wavy {short(stack.wavy)}`)
		end
		table.insert(out, table.concat(said, ", "))
	end
	return table.concat(out, "; ")
end

-- The stack that lies under ground called `surface`.
function Core.stack_under(stacks, surface)
	local rest
	for _, stack in stacks do
		if stack.under == nil then
			rest = rest or stack
		else
			for _, name in stack.under do
				if spelt(name) == spelt(surface) then
					return stack
				end
			end
		end
	end
	return rest
end

-- The ground new land of these stacks is covered in: the first they are
-- written for, or nil when they lie under any ground.
function Core.covering(stacks)
	local first = stacks[1]
	return first and first.under and first.under[1]
end

-- The bands of one stack under ground `height` metres up: each layer's
-- ground, how deep it starts and how deep it ends (nil for the last).
function Core.bands(stack, surface, height)
	local out, from = {}, 0
	local function band(ground, bottom)
		local ends
		if bottom.to then
			ends = math.max(from, (height or 0) - bottom.to)
		elseif bottom.thick then
			ends = from + bottom.thick
		end
		table.insert(out, { ground = ground, from = from, to = ends })
		from = ends or from
		return ends ~= nil
	end
	if stack == nil then
		return { { ground = surface, from = 0 } }
	end
	local open = band(surface, stack.top)
	for _, layer in stack.layers do
		open = band(layer.ground, layer)
	end
	if open then
		table.insert(out, { ground = "Rock", from = from })
	end
	return out
end

-- The ground `depth` metres down in `bands`.
function Core.band_at(bands, depth)
	for _, band in bands do
		if band.to == nil or depth < band.to then
			return band.ground
		end
	end
	return bands[#bands].ground
end

local VEIN_SHAPES = { pocket = "pockets", pockets = "pockets", seam = "seams", seams = "seams", thread = "threads", threads = "threads" }

local function share_of(word)
	local percent = string.match(word, "^(.*)%%$")
	local n = tonumber(percent or word)
	if n == nil then
		return nil
	end
	n = if percent then n / 100 else n
	if n < 0 or n > 0.12 + 1e-9 then
		return nil
	end
	return n
end

-- Reads the ore: a list of veins, each `{ground, within = {grounds} or
-- nil for every layer under the top one, share = {first, last}, size,
-- from, to or nil for all the way down, shape}`.
function Core.read_veins(text, names)
	local veins, problems = {}, {}
	for _, entry in entries(text) do
		local named, settings = string.match(entry, "^([^:]*):(.*)$")
		if named == nil then
			named, settings = entry, ""
		end
		local list = grounds(named, names)
		if list == nil or #list ~= 1 then
			table.insert(problems, `"{entry}" should start with the one ground the ore is made of, such as "Basalt: in Rock, share 0.03", so it is left out`)
			continue
		end
		local vein = { ground = list[1], share = { 0.02, 0.02 }, size = 3, from = 0, shape = "pockets" }
		local label = Core.said(vein.ground)
		for _, part in parts(settings) do
			local key, value = string.match(part, "^(%S+)%s*(.*)$")
			key = string.lower(key)
			local bad = false
			if key == "in" then
				vein.within = grounds(value, names)
				bad = vein.within == nil or #vein.within == 0
				if bad then
					vein.within = nil
				end
			elseif key == "share" then
				local first, last = string.match(value, "^([^/]+)/(.+)$")
				local a, b = share_of(first or value), share_of(last or value)
				bad = a == nil or b == nil
				if not bad then
					vein.share = { a, b }
				end
			elseif key == "size" then
				local n = number(value, 0.1, 500)
				bad = n == nil
				vein.size = n or vein.size
			elseif key == "from" then
				local n = number(value, 0, 10000)
				bad = n == nil
				vein.from = n or vein.from
			elseif key == "to" then
				vein.to = number(value, 0, 10000)
				bad = vein.to == nil
			elseif key == "shape" then
				bad = VEIN_SHAPES[string.lower(value)] == nil
				vein.shape = VEIN_SHAPES[string.lower(value)] or vein.shape
			else
				bad = true
			end
			if bad then
				table.insert(problems, `{label} has "{part}", which doesn't read, so it is left out`)
			end
		end
		if vein.to and vein.to <= vein.from then
			table.insert(problems, `{label} ends at {short(vein.to)} metres deep, above where it starts, so it is left out`)
		else
			table.insert(veins, vein)
		end
	end
	return veins, problems
end

function Core.write_veins(veins)
	local out = {}
	for _, vein in veins do
		local said = {}
		if vein.within then
			table.insert(said, `in {listed(vein.within)}`)
		end
		if vein.shape ~= "pockets" then
			table.insert(said, `shape {vein.shape}`)
		end
		local a, b = vein.share[1], vein.share[2]
		-- A share that changes with depth needs somewhere to end.
		if a == b or vein.to == nil then
			table.insert(said, `share {short(a)}`)
		else
			table.insert(said, `share {short(a)}/{short(b)}`)
		end
		table.insert(said, `size {short(vein.size)}`)
		if vein.from > 0 then
			table.insert(said, `from {short(vein.from)}`)
		end
		if vein.to then
			table.insert(said, `to {short(vein.to)}`)
		end
		table.insert(out, `{vein.ground}: {table.concat(said, ", ")}`)
	end
	return table.concat(out, "; ")
end

-- How much of the ground `depth` metres down in `bands` is each vein, by
-- its place in the list, from 0 to 1. Where two meet the first wins, so
-- each takes its share of what the ones before it leave. `left` is what
-- any before the list left.
function Core.shares_at(veins, bands, depth, left)
	local host = Core.band_at(bands, depth)
	local out, left = {}, left or 1
	for i, vein in veins do
		local share = 0
		local under_top = depth >= (bands[1].to or math.huge)
		local hosted = under_top
		if vein.within then
			hosted = false
			for _, name in vein.within do
				hosted = hosted or spelt(name) == spelt(host)
			end
		end
		if hosted and depth >= vein.from and (vein.to == nil or depth <= vein.to) then
			share = vein.share[1]
			if vein.to then
				share += (vein.share[2] - vein.share[1]) * (depth - vein.from) / (vein.to - vein.from)
			end
		end
		share *= left
		left -= share
		out[i] = share
	end
	return out, left, host
end

---------------------------------------------------------------------------
-- A flat game's ground, a cell at a time
---------------------------------------------------------------------------

local function stir(h, n)
	h = bit32.bxor(h, n % 65536)
	h = (h * 40503 + 12345) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 15))
	h = (h * 30011 + 7) % 4294967296
	return bit32.bxor(h, bit32.rshift(h, 13))
end

-- A number from 0 to 1 for a cell, the same on every machine.
local function chance(mine, salt, column, row)
	-- What the mine's number and the salt come to is the same for every cell.
	local begun = mine.begun
	if begun == nil then
		begun = {}
		mine.begun = begun
	end
	local h = begun[salt]
	if h == nil then
		h = stir(stir(2166136261, mine.seed), salt)
		begun[salt] = h
	end
	return stir(stir(h, column + 32768), row + 32768) / 4294967296
end

-- What a cell of a flat mine is: its ground, and whether that is a vein's.
-- `mine` is `{bands, veins, caves, seed, size}`: its layers, its ore, the
-- share of it that is open caves, and how wide a cell is. An open cell has
-- no ground. With more veins to look for than these, it also says what
-- share these leave: `mine.left` when the next ones are looked for.
function Core.cell(mine, column, row)
	local depth = (row - 0.5) * mine.size
	-- A whole row lies at one depth.
	if mine.row ~= row then
		local shares, still, host = Core.shares_at(mine.veins, mine.bands, depth, mine.left)
		mine.row, mine.shares, mine.still, mine.host = row, shares, still, host
	end
	local shares, host = mine.shares, mine.host
	if mine.left == nil and mine.caves > 0 and depth > mine.size * 3 then
		-- Caves lie in long low rooms, three cells by two.
		if chance(mine, 90, column // 3, row // 2) < mine.caves then
			return nil, false
		end
	end
	for at, vein in mine.veins do
		local share, i = shares[at], vein.place or at
		if share <= 0 then
			continue
		end
		local across = math.max(1, math.floor(vein.size / mine.size + 0.5))
		local lump
		if vein.shape == "seams" then
			-- A seam runs on along its row, stepping up or down now and then.
			local step = math.floor(chance(mine, 40 + i, column // 7, 0) * 3)
			lump = chance(mine, i, column // 24, (row + step) // across)
		elseif vein.shape == "threads" then
			-- A thread leans down through the ground, one cell wide.
			local lean = if chance(mine, 60 + i, 0, row // 9) < 0.5 then 1 else -1
			lump = chance(mine, i, column + lean * row, row // 9)
		else
			lump = chance(mine, i, column // across, row // across)
		end
		-- A lump holds more than its share, and its edge is broken up.
		local full = if vein.shape == "pockets" and across > 1 then 0.6 else 0.9
		if lump < share / full and chance(mine, 20 + i, column, row) < full then
			return vein.ground, true
		end
	end
	return host, false, mine.still
end

---------------------------------------------------------------------------
-- Balance
---------------------------------------------------------------------------

-- How big a tool's bite is out of solid ground, in cubic metres.
function Core.bite_volume(tool)
	local r = tool.bite
	if tool.shape == "block" then
		return 8 * r * r * r
	elseif tool.shape == "cylinder" then
		return 2 * math.pi * r * r * r
	end
	return 4 / 3 * math.pi * r * r * r
end

-- What a tool earns digging `depth` metres down: money a second, the
-- seconds a bite takes there, whether it can dig there at all and how many
-- things a second go in the bag. A bite into a face takes about half its
-- ball.
function Core.earns(rules, tool, veins, bands, depth)
	local shares, left, host = Core.shares_at(veins, bands, depth)
	local base = Core.rule(rules, host)
	local seconds = Core.seconds(base, tool)
	if seconds == nil then
		return 0, nil, false, 0
	end
	local things = if base.gives then left * base.per else 0
	local worth = things * base.worth
	for i, vein in veins do
		local rule = Core.rule(rules, vein.ground)
		local own = Core.seconds(rule, tool)
		if own and rule.gives then
			things += shares[i] * rule.per
			worth += shares[i] * rule.per * rule.worth
			seconds += shares[i] * (own - seconds)
		end
	end
	local rate = Core.bite_volume(tool) / 2 / math.max(seconds, 0.05)
	return worth * rate, seconds, true, things * rate
end

-- How fast a player gets about underground, in metres a second.
local GETS_ABOUT = 3

-- What `tool` earns a second at `depth` metres with `bag` to carry it in,
-- counting the way down and back up each time the bag is full.
function Core.earns_with(rules, tool, bag, veins, bands, depth)
	local earned, _, _, things = Core.earns(rules, tool, veins, bands, depth)
	if bag and things > 0 then
		local digs = bag.room / things
		earned *= digs / (digs + 2 * depth / GETS_ABOUT)
	end
	return earned
end

-- How a player goes up through the tools: for each, the depth it earns
-- the most at down to `deepest`, what it earns there in a minute, and how
-- many minutes of play buy what comes `after`: the next tool with the next
-- bag, or every bag that is left once it has the last tool.
function Core.climb(rules, tools, bags, veins, bands, deepest)
	local out = {}
	for i, tool in tools do
		local bag = bags[math.min(i, #bags)]
		local best, at = 0, 0
		for step = 0, 40 do
			local depth = deepest * step / 40
			local earned = Core.earns_with(rules, tool, bag, veins, bands, depth)
			if earned > best then
				best, at = earned, depth
			end
		end
		local after, price = Core.next_buys(tools, bags, i)
		table.insert(out, {
			tool = tool.name,
			depth = at,
			a_minute = best * 60,
			minutes = if after and best > 0 then price / (best * 60) else nil,
			after = after,
		})
	end
	return out
end

-- What a player with the tool at `place` saves up for, in words, and what
-- it costs in all. Nil once there is nothing left to buy.
function Core.next_buys(tools, bags, place)
	local names, price = {}, 0
	local tool = tools[place + 1]
	if tool then
		names[1], price = tool.name, tool.price
	end
	for n = place + 1, if tool then math.min(place + 1, #bags) else #bags do
		table.insert(names, bags[n].name)
		price += bags[n].price
	end
	if #names == 0 then
		return nil, 0
	end
	return spoken(names), price
end

---------------------------------------------------------------------------
-- What is wrong, and how to put it right
---------------------------------------------------------------------------

-- Looks a whole world of digging over. `world` holds `rules`, `tools`,
-- `bags`, `stacks`, `veins`, and what the land is, where it is known:
-- `surface` (the ground most of it is covered in), `spacing` (metres between
-- the places its height is kept), `room` (metres of ground under the
-- player's feet) and `sheer`. Gives a list of
-- `{bad, says}`: bad ones stop a player, the rest are worth a look.
function Core.check(world)
	local out = {}
	local function say(bad, says)
		table.insert(out, { bad = bad, says = says })
	end
	local rules, tools, veins = world.rules, world.tools, world.veins
	local items, past = Core.items(rules)
	if past > 0 then
		say(true, `The ground gives {#items + past} different things and a bag has {Core.MOST_ITEMS} places, so {past} can't be carried: let some grounds give the same thing.`)
	end
	if #tools == 0 then
		say(true, "There are no tools: add one, such as \"Shovel: power 1, bite 0.9, reach 3.5\".")
	end
	local best = 0
	for _, tool in tools do
		best = math.max(best, tool.tier)
		if world.spacing and tool.bite < world.spacing * 0.9 then
			say(false, `{tool.name} bites {short(tool.bite)} m on ground kept every {short(world.spacing)} m, so its holes come out soft: bite at least {short(math.ceil(world.spacing * 9) / 10)} m, or bring the ground's samples closer.`)
		elseif world.spacing and tool.bite > Core.widest_bite(world.spacing, 60) then
			local most = math.floor(Core.widest_bite(world.spacing, 60) * 10) / 10
			say(false, `{tool.name} bites {short(tool.bite)} m, and on ground kept every {short(world.spacing)} m one bite reaches {short(most)} m at most: put the ground's samples further apart for wider ones.`)
		end
	end
	for i = 2, #tools do
		if tools[i].price <= 0 then
			say(false, `{tools[i].name} is free, so players skip {tools[i - 1].name}: give it a price.`)
		end
	end
	local in_layers = {}
	for _, stack in world.stacks do
		for _, layer in stack.layers do
			in_layers[plain(layer.ground)] = true
		end
	end
	if world.surface and #world.stacks > 0 and Core.stack_under(world.stacks, world.surface) == nil then
		local covered = {}
		for _, stack in world.stacks do
			for _, name in stack.under do
				table.insert(covered, name)
			end
		end
		say(
			true,
			`The land is covered in {Core.label(rules, world.surface)}, and its layers only lie under {spoken(covered)}, so nothing lies under it: start them with {world.surface}, or with "all" to lie under any ground.`
		)
	end
	for _, vein in veins do
		local label = Core.said(vein.ground)
		local rule = rules.rows[rules.by[spelt(vein.ground)]]
		if rule == nil or rule.gives == nil then
			say(true, `{label} runs through the ground but gives nothing: say what it gives, such as "{vein.ground}: gives Coal 2, worth 6, ore".`)
		else
			label = Core.label(rules, vein.ground)
			if rule.never then
				say(true, `{label} can never be dug, so nobody gets it: give it a hardness.`)
			elseif rule.tier > best then
				say(true, `{label} needs a tool of tier {short(rule.tier)} and the best is tier {short(best)}: add one, or lower the ore's tier.`)
			end
			if not rule.ore then
				say(false, `{label} isn't marked "ore", so detectors don't find it.`)
			end
		end
		if world.room and vein.from >= world.room then
			say(true, `{label} starts {short(vein.from)} m down and the ground is about {short(world.room)} m deep, so nobody reaches it: raise it, or lower the ground's least height.`)
		end
		if world.spacing and vein.size < world.spacing * 2 then
			say(false, `{label} is {short(vein.size)} m across on ground kept every {short(world.spacing)} m, so its lumps are made {short(world.spacing * 2)} m.`)
		end
		if in_layers[plain(vein.ground)] then
			say(false, `{Core.said(vein.ground)} is a layer and an ore at once, so players can't tell them apart: make one of another ground.`)
		end
		if vein.within then
			local met = false
			for _, name in vein.within do
				met = met or in_layers[plain(name)] == true
			end
			if not met and #world.stacks > 0 and not (#vein.within == 1 and plain(vein.within[1]) == "rock") then
				say(true, `{label} runs through {spoken(vein.within)}, which no layer is made of, so there is none: name a layer it can lie in.`)
			end
		end
	end
	if #world.stacks > 0 or #veins > 0 then
		if world.sheer == false then
			say(false, "Digs lower the ground instead of cutting their own shape, so tunnels fall open: turn on sheer digs.")
		end
	end
	local bag = world.bags[1]
	if bag and tools[1] and #items > 0 then
		local most = 0
		for _, row in rules.rows do
			if row.gives and Core.can(row, tools[1]) == "ok" then
				most = math.max(most, row.per)
			end
		end
		local bite = Core.bite_volume(tools[1]) / 2 * most
		if bite > bag.room / 3 then
			say(false, `{bag.name} holds {short(bag.room)} and one bite can give {short(math.ceil(bite))}, so it fills in a few bites: give it more room.`)
		end
	end
	-- Money only matters where there is something to buy with it.
	if world.bands and (#tools > 1 or #world.bags > 1) then
		local climb = Core.climb(rules, tools, world.bags, veins, world.bands, math.min(world.room or math.huge, world.deepest or 60))
		local top = true
		for _, step in climb do
			top = top and step.depth <= 1
			if step.a_minute <= 0 then
				say(true, `{step.tool} finds nothing it can dig that is worth money, so its owner can never buy more: give a ground it digs a worth.`)
			elseif step.minutes and step.minutes > 30 then
				say(false, `Saving up for {step.after} takes about {short(math.ceil(step.minutes))} minutes of digging with {step.tool}: lower the price, or make the ore worth more.`)
			end
		end
		if top and #veins > 0 then
			say(false, "Every tool earns the most at the very top, so nobody needs to go down: make the ground there worth less, or the ore worth more.")
		end
	end
	return out
end

return Core
