-- What the game's digging words come to: its rules, tools, bags, layers
-- and ore read once, with everything that couldn't be read, and the
-- figures every page and answer of the kit shows.
local Core = require("game/core")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Strata = require("./strata")

local Figures = {}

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
	out.deepest = Strata.deepest(out.bands, out.veins)
	out.colours = Grounds.colours(read.surfaces or "")
	if read.flat then
		-- A flat game draws its blocks in the colours of its rules.
		for _, row in out.rules.rows do
			out.colours[row.name] = row.colour or out.colours[row.name]
		end
	end
	out.items = (Core.items(out.rules))
	out.label = function(ground)
		return Core.label(out.rules, ground)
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
		bands = figures.bands,
		veins = figures.veins,
		spacing = figures.spacing,
		sheer = figures.sheer,
		deepest = figures.deepest,
	})
	for _, bad in { true, false } do
		for _, row in rows do
			if (row.bad == true) == bad then
				table.insert(out, row)
			end
		end
	end
	return out
end

--- The drawing of what lies under the ground, and its colours by name.
function Figures.draw(figures, how)
	return Strata.draw({
		bands = figures.bands,
		veins = figures.veins,
		colours = figures.colours,
		label = figures.label,
	}, how)
end

--- How deep a player goes for `n` metres, as words.
function Figures.metres(n: number): string
	return `{Kit.figure(math.floor(n * 10 + 0.5) / 10)} m`
end

--- The layers from the top down as words: "Grass to 0.4 m, Earth to 3 m,
--- then Rock".
function Figures.layers(figures): string
	local words = {}
	for i, band in figures.bands do
		if i == #figures.bands then
			table.insert(words, `{if i > 1 then "then " else ""}{figures.label(band.ground)}{if i > 1 then " all the way down" else ""}`)
		else
			table.insert(words, `{figures.label(band.ground)} to {Figures.metres(band.to)}`)
		end
	end
	return table.concat(words, ", ")
end

--- What each tool earns, where, and how long until the next: rows for a
--- table and two charts.
function Figures.climb(figures)
	local climb =
		Core.climb(figures.rules, figures.tools, figures.bags, figures.veins, figures.bands, figures.deepest)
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
			depth = if step.a_minute > 0 then Figures.metres(step.depth) else "nowhere",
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
		if step.a_minute > 0 then
			table.insert(depths, { name = step.tool, depth = math.floor(step.depth * 10 + 0.5) / 10 })
		end
	end
	return { rows = rows, waits = waits, depths = depths, whole = whole, steps = climb }
end

--- Every ore: where it lies, what digs it and what it is worth.
function Figures.ores(figures)
	local rows = {}
	for i, vein in figures.veins do
		local rule = Core.rule(figures.rules, vein.ground)
		local digs
		for _, tool in figures.tools do
			if Core.can(rule, tool) == "ok" then
				digs = tool
				break
			end
		end
		table.insert(rows, {
			id = tostring(i),
			ore = figures.label(vein.ground),
			ground = Core.said(vein.ground),
			gives = if rule.gives then `{Kit.figure(rule.per)} {rule.gives}` else "nothing",
			worth = rule.worth * rule.per,
			from = Figures.metres(vein.from),
			to = if vein.to and vein.to < 1000 then Figures.metres(vein.to) else "all the way",
			tool = if digs then digs.name else "no tool",
			seconds = if digs then math.floor(Core.seconds(rule, digs) * 10 + 0.5) / 10 else 0,
			state = if digs and rule.gives then "Found" else "Out of reach",
		})
	end
	return rows
end

return Figures
