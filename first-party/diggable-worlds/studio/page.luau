-- The popup's lists, and the words the game keeps them as. A person edits
-- a list of layers, ores, grounds, tools or bags a row at a time; the game
-- keeps each list as one line of words, the same line an assistant writes.
-- These turn one into the other and back.
local Core = require("game/core")
local Grounds = require("./grounds")
local Kit = require("./kit")

local Page = {}

-- The row that stands for every ground with no rule of its own.
Page.REST = "Everything else"

local SHAPES = { pockets = "Pockets", seams = "Seams", threads = "Threads" }
local BITES = { ball = "Round", block = "Square", cylinder = "Upright shaft" }

local function shape_of(names, word, start)
	for shape, said in names do
		if type(word) == "string" and (Core.plain(said) == Core.plain(word) or shape == Core.plain(word)) then
			return shape
		end
	end
	return start
end

local function whole(n)
	return if type(n) == "number" and n == n then n else nil
end

-- `n` held from `low` to `high`, or `start` when a row has none.
local function held(n, low, high, start)
	return math.clamp(whole(n) or start, low, high)
end

local function word(value)
	return if type(value) == "string" then Core.trim(value) else ""
end

-- A person's own word may not hold the marks that part one entry from the
-- next.
local function clean(value)
	return (string.gsub(string.gsub(word(value), "[,;:#\n\r]", " "), "%s+", " "))
end

local function rounded(n, places)
	local by = 10 ^ places
	return math.floor(n * by + 0.5) / by
end

---------------------------------------------------------------------------
-- Layers
---------------------------------------------------------------------------

--- The list of layers under ground called `surface`: `rows`, how deep the
--- top one goes, and how far they all wander up and down.
function Page.layer_rows(text: string, surface: string)
	local stack = Core.stack_under((Core.read_layers(text, Grounds.KNOWN)), surface)
	local rows = {}
	if stack == nil then
		return { rows = rows, top = 0.4, wavy = 0 }
	end
	for _, layer in stack.layers do
		table.insert(rows, {
			ground = Core.said(layer.ground),
			ends = if layer.to then "Down to a height" elseif layer.thick then "Metres thick" else "All the way down",
			amount = layer.to or layer.thick or 0,
		})
	end
	return { rows = rows, top = stack.top.thick or 0.4, wavy = stack.wavy or 0 }
end

--- `text` with the layers under `surface` as the list's rows say, and what
--- a row should say when it can't be read.
function Page.layers_of(text: string, surface: string, list: { any }, top: number?, wavy: number?): (string, { string })
	local stacks, problems = Core.read_layers(text, Grounds.KNOWN), {}
	local stack = Core.stack_under(stacks, surface)
	if stack == nil then
		stack = { layers = {} }
		table.insert(stacks, stack)
	end
	local layers = {}
	for i, row in list do
		local ground = Grounds.named(row.ground)
		if ground == nil then
			table.insert(problems, `Layer {i} has no ground: pick one.`)
			continue
		end
		local layer = { ground = ground }
		local ends = word(row.ends)
		if ends == "Down to a height" then
			layer.to = rounded(held(row.amount, -10000, 10000, 0), 2)
		elseif i < #list then
			-- One with a layer under it has to end somewhere.
			local thick = whole(row.amount)
			layer.thick = rounded(if thick and thick > 0 then held(thick, 0.1, 10000, 3) else 3, 2)
		end
		table.insert(layers, layer)
	end
	-- The last one goes the rest of the way, whatever its row says.
	local last = layers[#layers]
	if last then
		last.thick, last.to = nil, nil
	end
	stack.top = { thick = rounded(held(top, 0, 1000, 0.4), 2) }
	stack.wavy = if held(wavy, 0, 100, 0) > 0 then rounded(held(wavy, 0, 100, 0), 2) else nil
	stack.layers = layers
	if #layers == 0 then
		table.remove(stacks, table.find(stacks, stack) :: number)
	end
	return Core.write_layers(stacks), problems
end

--- `text` written so that new land is covered in `surface`: the layers that
--- lie under it come first, and say its name.
function Page.on_top(text: string, surface: string): string
	local stacks = Core.read_layers(text, Grounds.KNOWN)
	local stack = Core.stack_under(stacks, surface)
	if stack == nil or Core.covering(stacks) == surface then
		return text
	end
	local under = { surface }
	if stack.under == nil then
		-- Those for any ground stay so too.
		stack = table.clone(stack)
	else
		table.remove(stacks, table.find(stacks, stack) :: number)
		for _, name in stack.under do
			if name ~= surface then
				table.insert(under, name)
			end
		end
	end
	stack.under = under
	table.insert(stacks, 1, stack)
	return Core.write_layers(stacks)
end

---------------------------------------------------------------------------
-- Ore
---------------------------------------------------------------------------

--- The list of ores in `text`.
function Page.ore_rows(text: string)
	local rows = {}
	for _, vein in (Core.read_veins(text, Grounds.KNOWN)) do
		local within = {}
		for _, name in vein.within or {} do
			table.insert(within, Core.said(name))
		end
		table.insert(rows, {
			ground = Core.said(vein.ground),
			inside = table.concat(within, ", "),
			shape = SHAPES[vein.shape],
			share = rounded(vein.share[1] * 100, 2),
			deep_share = rounded(vein.share[2] * 100, 2),
			size = vein.size,
			from = vein.from,
			to = vein.to or 0,
		})
	end
	return rows
end

--- The words for the list's ores, and what a row should say when it can't
--- be read.
function Page.veins_of(list: { any }): (string, { string })
	local veins, problems = {}, {}
	for i, row in list do
		local ground = Grounds.named(row.ground)
		if ground == nil then
			table.insert(problems, `Ore {i} has no ground: pick the one it is made of.`)
			continue
		end
		local label = Core.said(ground)
		local within
		for part in string.gmatch(word(row.inside), "[^,]+") do
			part = Core.trim(part)
			local name = Grounds.named(part)
			if name then
				within = within or {}
				table.insert(within, name)
			elseif part ~= "" then
				table.insert(problems, `{label} runs through "{part}", which is no kind of ground.`)
			end
		end
		local from, to = held(row.from, 0, 10000, 0), held(row.to, 0, 10000, 0)
		if to > 0 and to <= from then
			table.insert(problems, `{label} ends {Core.short(to)} m down, above where it starts.`)
			to = 0
		end
		local first = held(row.share, 0, 12, 2) / 100
		local last = held(row.deep_share, 0, 12, first * 100) / 100
		table.insert(veins, {
			ground = ground,
			within = within,
			share = { rounded(first, 4), if to > 0 then rounded(last, 4) else rounded(first, 4) },
			size = rounded(held(row.size, 0.1, 500, 3), 2),
			from = rounded(from, 2),
			to = if to > 0 then rounded(to, 2) else nil,
			shape = shape_of(SHAPES, row.shape, "pockets"),
		})
	end
	if #veins > 16 then
		table.insert(problems, "Land has at most 16 ores, so the last ones are left out.")
		veins = table.move(veins, 1, 16, 1, {})
	end
	return Core.write_veins(veins), problems
end

---------------------------------------------------------------------------
-- What each ground gives
---------------------------------------------------------------------------

--- The grounds in `text` as two lists, the one for everything else last:
--- what each is to dig, and what players see of it.
function Page.rule_rows(text: string)
	local rules = Core.read_ground(text, Grounds.KNOWN)
	local rows, names = {}, {}
	local function add(ground, rule)
		table.insert(rows, {
			ground = ground,
			gives = rule.gives or "",
			worth = rule.worth,
			hard = rule.hard,
			tier = rule.tier,
			ore = rule.ore,
			never = rule.never,
		})
		if ground ~= Page.REST then
			table.insert(names, {
				ground = ground,
				called = rule.called or "",
				colour = rule.colour or "",
				count = rule.per,
			})
		end
	end
	for _, rule in rules.rows do
		add(Core.said(rule.name), rule)
	end
	add(Page.REST, rules.rest)
	return rows, names
end

--- The words for the two lists' grounds, and what a row should say when it
--- can't be read. `names` is what players see of them, and a ground it
--- doesn't have is called what it is.
function Page.ground_of(list: { any }, names: { any }?): (string, { string })
	local rules, problems = { rows = {}, by = {}, rest = nil }, {}
	local seen = {}
	for i, row in names or {} do
		local ground = Grounds.named(row.ground)
		if ground == nil then
			table.insert(problems, `Name {i} has no ground: pick the one it names.`)
		elseif seen[ground] == nil then
			seen[ground] = row
		end
	end
	for i, row in list do
		local rest = Core.plain(word(row.ground)) == Core.plain(Page.REST)
		local ground = Grounds.named(row.ground)
		if ground == nil and not rest then
			table.insert(problems, `Row {i} has no ground: pick one.`)
			continue
		end
		local look = ground and seen[ground] or {}
		local gives, called = clean(row.gives), clean(look.called)
		-- A number at the end would read as how many it gives.
		gives = Core.trim((string.gsub(gives, "%s+[%d%.]+$", "")))
		local rule = {
			name = ground or "all",
			hard = rounded(held(row.hard, 0, 600, 1), 2),
			never = row.never == true,
			tier = math.floor(held(row.tier, 0, 20, 0) + 0.5),
			per = rounded(held(look.count, 0.01, 1000, 1), 2),
			gives = if gives ~= "" then gives else nil,
			worth = rounded(held(row.worth, 0, 1e6, 0), 2),
			called = if called ~= "" then called else nil,
			ore = row.ore == true,
			colour = Grounds.hex(look.colour),
		}
		if rest then
			rules.rest = rule
		elseif rules.by[ground] then
			table.insert(problems, `{Core.said(ground)} is there twice, so the second is left out.`)
		else
			table.insert(rules.rows, rule)
			rules.by[ground] = #rules.rows
		end
	end
	rules.rest = rules.rest or { name = "all", hard = 1, never = false, tier = 0, per = 1, worth = 0, ore = false }
	return Core.write_ground(rules), problems
end

---------------------------------------------------------------------------
-- Tools and bags
---------------------------------------------------------------------------

function Page.tool_rows(text: string)
	local rows = {}
	for _, tool in (Core.read_tools(text)) do
		table.insert(rows, {
			name = tool.name,
			power = tool.power,
			bite = tool.bite,
			reach = tool.reach,
			tier = tool.tier,
			price = tool.price,
			shape = BITES[tool.shape],
		})
	end
	return rows
end

function Page.tools_of(list: { any }): (string, { string })
	local tools, problems = {}, {}
	for i, row in list do
		local name = clean(row.name)
		if name == "" then
			table.insert(problems, `Tool {i} has no name.`)
			continue
		end
		table.insert(tools, {
			name = name,
			power = rounded(held(row.power, 0.05, 1000, 1), 2),
			bite = rounded(held(row.bite, 0.1, 16, 0.9), 2),
			reach = rounded(held(row.reach, 0.2, 200, 3.5), 2),
			tier = math.floor(held(row.tier, 0, 20, 0) + 0.5),
			price = rounded(held(row.price, 0, 1e9, 0), 2),
			shape = shape_of(BITES, row.shape, "ball"),
		})
	end
	if #tools > Core.MOST_TOOLS then
		table.insert(problems, `A game has at most {Core.MOST_TOOLS} tools, so the last ones are left out.`)
		tools = table.move(tools, 1, Core.MOST_TOOLS, 1, {})
	end
	return Core.write_tools(tools), problems
end

function Page.bag_rows(text: string)
	local rows = {}
	for _, bag in (Core.read_bags(text)) do
		table.insert(rows, { name = bag.name, room = bag.room, price = bag.price })
	end
	return rows
end

function Page.bags_of(list: { any }): (string, { string })
	local bags, problems = {}, {}
	for i, row in list do
		local name = clean(row.name)
		if name == "" then
			table.insert(problems, `Bag {i} has no name.`)
			continue
		end
		table.insert(bags, {
			name = name,
			room = rounded(held(row.room, 1, 1e6, 30), 2),
			price = rounded(held(row.price, 0, 1e9, 0), 2),
		})
	end
	if #bags > Core.MOST_BAGS then
		table.insert(problems, `A game has at most {Core.MOST_BAGS} bags, so the last ones are left out.`)
		bags = table.move(bags, 1, Core.MOST_BAGS, 1, {})
	end
	return Core.write_bags(bags), problems
end

---------------------------------------------------------------------------
-- Blocks
---------------------------------------------------------------------------

--- Which ground each block of a world made of blocks is, from words such as
--- "1 Grass, 2 Ground, 3 Gold ore", written the way the game keeps them. A
--- ground goes by its own name or by what `rules` call it. Stops with the
--- reason when they can't be read.
function Page.blocks_of(text: string, rules): string
	local out, seen, called = {}, {}, {}
	for _, row in rules.rows do
		if row.called then
			called[Core.plain(row.called)] = row.name
		end
	end
	for entry in string.gmatch(text, "[^,;\n]+") do
		entry = Core.trim(entry)
		if entry == "" then
			continue
		end
		local digits, word = string.match(entry, "^(%d+)%s*[:=]?%s*(.-)$")
		local number, ground = tonumber(digits), word and (Grounds.named(word) or called[Core.plain(word)])
		if number == nil or number < 1 or number > 255 or ground == nil then
			Kit.stop(
				`"{entry}" isn't a block and its ground. Write each as the block's number, from 1 to 255, and one ground: "1 Grass, 2 Ground, 3 Rock".`
			)
		elseif seen[number] then
			Kit.stop(`Block {number} is there twice, and a block is one ground only.`)
		end
		seen[number] = true
		table.insert(out, `{number} {ground}`)
	end
	if #out == 0 then
		Kit.stop('Say which ground each block is: "1 Grass, 2 Ground, 3 Rock".')
	end
	return table.concat(out, ", ")
end

--- The list of a world's own blocks: `blocks` is what `Figures.of` found.
function Page.block_rows(blocks: { any }?)
	local rows = {}
	for _, block in blocks or {} do
		if block.own then
			table.insert(rows, { block = block.number, ground = Core.said(block.ground) })
		end
	end
	return rows
end

--- The words for the list's blocks, and what a row should say when it can't
--- be read. `blocks` is what the game has now: a block with no colour of
--- its own isn't on the list, so it stays what it is.
function Page.blocks_from(list: { any }, blocks: { any }?): (string, { string })
	local out, problems, seen = {}, {}, {}
	for i, row in list do
		local number, ground = math.floor(held(row.block, 0, 256, 0) + 0.5), Grounds.named(row.ground)
		if number < 1 or number > 255 then
			table.insert(problems, `Block row {i} needs a block's number, from 1 to 255.`)
		elseif ground == nil then
			table.insert(problems, `Block {number} has no ground: pick one.`)
		elseif seen[number] then
			table.insert(problems, `Block {number} is there twice, so the second is left out.`)
		else
			seen[number] = true
			table.insert(out, `{number} {ground}`)
		end
	end
	for _, block in blocks or {} do
		if not block.own and not seen[block.number] then
			table.insert(out, `{block.number} {block.ground}`)
		end
	end
	return table.concat(out, ", "), problems
end

---------------------------------------------------------------------------
-- The whole page
---------------------------------------------------------------------------

--- The popup's values for a world of `texts`: {layers, veins, ground,
--- tools, bags, surface, blocks}.
function Page.fill(texts)
	local layers = Page.layer_rows(texts.layers, texts.surface)
	local rules, names = Page.rule_rows(texts.ground)
	return {
		surface_name = Core.said(texts.surface),
		top_thick = layers.top,
		layers_wander = layers.wavy,
		layer_list = layers.rows,
		ore_list = Page.ore_rows(texts.veins),
		rule_list = rules,
		name_list = names,
		tool_list = Page.tool_rows(texts.tools),
		bag_list = Page.bag_rows(texts.bags),
		block_list = Page.block_rows(texts.blocks),
	}
end

return Page
