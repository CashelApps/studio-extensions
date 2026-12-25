-- What the game's digging words come to: its rules, tools, bags, layers
-- and ore read once, with everything that couldn't be read, and the
-- figures every page and answer of the kit shows.
local Core = require("game/core")
local Grounds = require("./grounds")
local Kit = require("./kit")

local Figures = {}

--- How many metres of ground lie under the top of `read`, where that is
--- known: a flat game's mine and a piece of land both have a bottom.
function Figures.room(read): number?
	if read.flat then
		local settings = read.mine and read.mine.settings
		return settings and (settings.deep or 100) * (settings.cell_metres or 1)
	end
	local land = read.land
	return if land and not land.endless and (land.low or 0) < 0 then -land.low else nil
end

-- How far down a look at these layers and ore goes, in metres.
local function deepest(bands, veins)
	local deep = 8
	local last = bands[#bands]
	if last then
		deep = math.max(deep, last.from * 1.45 + 2)
	end
	for _, vein in veins do
		deep = math.max(deep, vein.from * 1.5 + 2, math.min(vein.to or 0, vein.from * 2 + 10))
	end
	return math.min(deep, 400)
end

--- Reads `read`, what `World.read` answers or the same texts from
--- elsewhere: {ground, tools, bags, layers, veins, surface, sheer,
--- spacing, surfaces}.
function Figures.of(read)
	local out = { problems = {}, surface = read.surface or "Grass", sheer = read.sheer, spacing = read.spacing }
	local function take(value, problems)
		for _, problem in problems or {} do
			table.insert(out.problems, problem)
		end
		return value
	end
	out.rules = take(Core.read_ground(read.ground, Grounds.KNOWN))
	out.tools = take(Core.read_tools(read.tools))
	out.bags = take(Core.read_bags(read.bags))
	out.stacks = take(Core.read_layers(read.layers, Grounds.KNOWN))
	out.veins = take(Core.read_veins(read.veins, Grounds.KNOWN))
	out.stack = Core.stack_under(out.stacks, out.surface)
	out.bands = Core.bands(out.stack, out.surface, read.height or 0)
	out.deepest = deepest(out.bands, out.veins)
	out.room = Figures.room(read)
	out.colours = Grounds.colours(read.surfaces or "")
	if read.flat then
		-- A flat game draws its blocks in the colours of its rules.
		for _, row in out.rules.rows do
			out.colours[row.name] = row.colour or out.colours[row.name]
		end
	end
	-- A world made of blocks has no layers: its own scripts say what lies
	-- where, and each block's number is one ground.
	if read.blocks then
		out.blocks = {}
		for number, ground in string.gmatch(read.blocks.which, "(%d+)%s+(%a+)") do
			number = tonumber(number)
			table.insert(out.blocks, {
				number = number,
				ground = ground,
				colour = read.blocks.colours[(number - 1) % 16 + 1],
				-- The colours a game never set are there all the same.
				own = read.blocks.own == 0 or number <= read.blocks.own,
			})
		end
	end
	out.items = (Core.items(out.rules))
	out.label = function(ground)
		return Core.label(out.rules, ground)
	end
	return out
end

-- What a world's blocks say about its rules: a block nothing digs, and
-- ore that no block is.
local function blocks_say(figures)
	local out, is = {}, {}
	for _, block in figures.blocks do
		is[block.ground] = true
	end
	if #figures.blocks == 0 then
		table.insert(out, {
			bad = true,
			says = "No block has its ground yet, so every one digs as plain Ground: say which block is which with set_rules' blocks.",
		})
		return out
	end
	local missing = {}
	for _, row in figures.rules.rows do
		if row.ore and not is[row.name] then
			table.insert(missing, figures.label(row.name))
		end
	end
	if #missing > 0 then
		table.insert(out, {
			bad = false,
			says = `No block is {Kit.join(missing, "or")} yet, so nobody digs any up: lay a block of it in the game's own script, and say which one with set_rules' blocks.`,
		})
	end
	return out
end

--- What is wrong with it and what would make it play better, the worst
--- first: {bad, says}.
function Figures.check(figures)
	local out = {}
	for _, problem in figures.problems do
		table.insert(out, { bad = true, says = `{problem}.` })
	end
	local rows = Core.check({
		rules = figures.rules,
		tools = figures.tools,
		bags = figures.bags,
		stacks = figures.stacks,
		surface = figures.surface,
		-- Nobody can tell how often ore turns up among a game's own blocks.
		bands = if figures.blocks then nil else figures.bands,
		veins = figures.veins,
		spacing = figures.spacing,
		sheer = figures.sheer,
		deepest = figures.deepest,
		room = figures.room,
	})
	if figures.blocks then
		Kit.add(rows, blocks_say(figures))
	end
	for _, bad in { true, false } do
		for _, row in rows do
			if (row.bad == true) == bad then
				table.insert(out, row)
			end
		end
	end
	return out
end

--- How deep a player goes for `n` metres, as words.
function Figures.metres(n: number): string
	return `{Kit.figure(math.floor(n * 10 + 0.5) / 10)} m`
end

--- The layers as a person sees them: two of one ground, one right under the
--- other, are one. Ore still lies by where each really starts.
function Figures.seen(figures)
	local out = {}
	for _, band in figures.bands do
		local above = out[#out]
		if above and figures.label(above.ground) == figures.label(band.ground) then
			above.to = band.to
		else
			table.insert(out, table.clone(band))
		end
	end
	return out
end

--- The layers from the top down as words: "Grass to 0.4 m, Earth to 3 m,
--- then Rock", or what each block is in a world made of them.
function Figures.layers(figures): string
	local words = {}
	if figures.blocks then
		for _, block in figures.blocks do
			if block.own then
				table.insert(words, `block {block.number} is {figures.label(block.ground)}`)
			end
		end
		return if #words > 0 then table.concat(words, ", ") else "blocks still to be given their ground"
	end
	local bands = Figures.seen(figures)
	for i, band in bands do
		if i == #bands then
			table.insert(words, `{if i > 1 then "then " else ""}{figures.label(band.ground)}{if i > 1 then " all the way down" else ""}`)
		else
			table.insert(words, `{figures.label(band.ground)} to {Figures.metres(band.to)}`)
		end
	end
	return table.concat(words, ", ")
end

-- What each tool earns in a world made of blocks, as `Core.climb` gives
-- it: on the best plain block it digs. How often ore turns up there is up
-- to the game's own scripts, so a player who finds some earns more.
local function blocks_climb(figures)
	local out = {}
	for i, tool in figures.tools do
		local best, on = 0, nil
		for _, block in figures.blocks do
			if block.own and not Core.rule(figures.rules, block.ground).ore then
				local earned = Core.earns(figures.rules, tool, {}, { { ground = block.ground, from = 0 } }, 0)
				if earned > best then
					best, on = earned, figures.label(block.ground)
				end
			end
		end
		local after, price = Core.next_buys(figures.tools, figures.bags, i)
		table.insert(out, {
			tool = tool.name,
			depth = 0,
			on = on,
			a_minute = best * 60,
			minutes = if after and best > 0 then price / (best * 60) else nil,
			after = after,
		})
	end
	return out
end

--- What each tool earns, where, and how long until the next: rows for a
--- table and two charts.
function Figures.climb(figures)
	local climb = if figures.blocks
		then blocks_climb(figures)
		else Core.climb(figures.rules, figures.tools, figures.bags, figures.veins, figures.bands, math.min(figures.room or math.huge, figures.deepest))
	local rows, waits, depths = {}, {}, {}
	local whole = 0
	for i, step in climb do
		local slow = step.minutes and step.minutes > 30
		if step.minutes then
			whole += step.minutes
			table.insert(waits, {
				name = step.after,
				minutes = math.floor(step.minutes * 10 + 0.5) / 10,
			})
		end
		table.insert(rows, {
			id = tostring(i),
			tool = step.tool,
			depth = if step.a_minute <= 0 then "nowhere" else step.on or Figures.metres(step.depth),
			earns = math.floor(step.a_minute * 10 + 0.5) / 10,
			after = step.after or "",
			wait = if step.minutes then Kit.minutes(step.minutes) elseif step.after then "never" else "the last tool",
			pace = if step.a_minute <= 0
				then "Earns nothing"
				elseif not step.after then "Top"
				elseif slow then "Slow"
				elseif step.minutes < 0.5 then "Very quick"
				else "Good",
		})
		if step.a_minute > 0 and not step.on then
			table.insert(depths, { name = step.tool, depth = math.floor(step.depth * 10 + 0.5) / 10 })
		end
	end
	return { rows = rows, waits = waits, depths = depths, whole = whole, steps = climb }
end

--- Every ore: where it lies, what digs it and what it is worth.
function Figures.ores(figures)
	local rows = {}
	local lying = figures.veins
	if figures.blocks then
		lying = {}
		for _, block in figures.blocks do
			if block.own and Core.rule(figures.rules, block.ground).ore then
				table.insert(lying, { ground = block.ground, block = block.number })
			end
		end
	end
	for i, vein in lying do
		local rule = Core.rule(figures.rules, vein.ground)
		local digs
		for _, tool in figures.tools do
			if Core.can(rule, tool) == "ok" then
				digs = tool
				break
			end
		end
		local from = if vein.block then `block {vein.block}` else Figures.metres(vein.from)
		local to = if vein.block then "" elseif vein.to and vein.to < 1000 then Figures.metres(vein.to) else "all the way"
		table.insert(rows, {
			id = tostring(i),
			ore = figures.label(vein.ground),
			ground = Core.said(vein.ground),
			gives = if rule.gives then `{Kit.figure(rule.per)} {rule.gives}` else "nothing",
			worth = rule.worth * rule.per,
			from = from,
			to = to,
			lies = if to == "" then from else `{from} to {to}`,
			tool = if digs then digs.name else "no tool",
			seconds = if digs then math.floor(Core.seconds(rule, digs) * 10 + 0.5) / 10 else 0,
			state = if digs and rule.gives and not (figures.room and vein.from and vein.from >= figures.room) then "Found" else "Out of reach",
		})
	end
	return rows
end

return Figures
