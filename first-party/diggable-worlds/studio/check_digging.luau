-- Reads the open game's digging: what is there, what is wrong with it and
-- what to do next. Changes nothing.
local Build = require("./build")
local Core = require("game/core")
local Dress = require("./dress")
local Figures = require("./figures")
local Hud = require("./hud")
local Kit = require("./kit")
local Place = require("./place")
local Steps = require("./steps")
local World = require("./world")

-- The parts of the screen, as the page's list names them.
local PART_NAMES = {
	money = "money",
	bag = "the bag",
	tools = "the tools",
	depth = "the depth",
	aim = "the bite",
	detector = "the ore detector",
	shop = "the shop",
}

-- What the game's parts say about each other: a digger with no charge to
-- throw, a mine with nothing to make, a screen behind the rules.
local function parts_say(read, figures, add)
	local known = read.site and read.site.settings.detail or 0
	known = if known > 0 then known else Core.DETAIL
	if read.site and read.spacing and read.spacing < known * 0.9 then
		add(true, "The land is finer than the digging rules know, so a wide blast may stop before its hole is dug: save the layers again on the Layers and ore page.")
	end
	local templates, widest = {}, 0
	for _, part in World.parts("charge") do
		widest = math.max(widest, part.settings.radius or 3)
		if part.template then
			templates[part.object] = true
		end
	end
	local slow = Build.slow_blast(widest, read)
	if slow then
		add(false, slow)
	end
	for _, digger in World.parts("digger") do
		local charge = digger.settings.charge
		if charge and not templates[charge] then
			add(true, `{digger.name} throws charges, and what it throws isn't one: add Blasting on the Player and shop page.`)
		end
		if (digger.settings.throws or 0) > 0 and not World.flat() then
			add(false, `{digger.name} throws rubble from every bite. It looks good and costs speed: keep it for one player.`)
		end
	end
	for _, mine in World.parts("flat_mine") do
		if mine.settings.cell == nil then
			add(true, `{mine.name} has no cell to make its ground from: make the mine again.`)
		end
	end
	local kept = Hud.kept(World.hud())
	local wordless = kept and Dress.wordless(kept.look)
	if wordless then
		add(true, wordless)
	end
	if World.hud() and Dress.stale(figures) then
		add(true, "The digging on screen shows older tools or prices than the game has: put it on the screen again on the On screen page.")
	end
end

function run(input)
	local read = World.read(Kit.given(input.arguments or {}, "land"))
	local steps = Steps.of(read)
	local figures = Figures.of(read)
	local begun = read.site ~= nil or read.layers ~= "" or read.veins ~= ""
	local problems = {}
	local function add(is_bad, says)
		table.insert(problems, {
			id = tostring(#problems + 1),
			kind = if is_bad then "Fix" else "Tip",
			tone = if is_bad then "error" else "neutral",
			says = says,
		})
	end
	if begun then
		for _, row in Figures.check(figures) do
			add(row.bad == true, row.says)
		end
		parts_say(read, figures, add)
		if read.site then
			for _, says in Place.short(Place.bottom(read)) do
				add(true, says)
			end
		end
	end
	table.sort(problems, function(a, b)
		if a.kind ~= b.kind then
			return a.kind == "Fix"
		end
		return tonumber(a.id) < tonumber(b.id)
	end)

	local lines = {}
	local place
	if read.flat then
		place = if read.mine then read.mine.name else "no mine yet"
	else
		place = if read.blocks
			then `{Kit.figure(read.blocks.size)} m wide, laid by the game's own scripts`
			elseif read.land
			then `{read.land.name} ({read.land.id}), {Kit.figure(read.land.size[1])} by {Kit.figure(read.land.size[2])} m, {string.lower(figures.label(read.surface))} on top`
			else "no land yet"
	end
	table.insert(lines, `{if read.flat then "Mine" elseif read.blocks then "Blocks" else "Land"}: {place}.`)
	if begun then
		local parts = { { "layers", read.layers }, { "veins", read.veins }, { "ground", read.ground }, { "tools", read.tools }, { "bags", read.bags } }
		if read.blocks then
			parts[1] = { "blocks", read.blocks.which }
			table.remove(parts, 2)
		else
			table.insert(lines, `Under it: {Figures.layers(figures)}.`)
		end
		for _, pair in parts do
			table.insert(lines, `{pair[1]}: {if pair[2] == "" then "(none)" else pair[2]}`)
		end
	end
	local who = {}
	for _, part in World.parts() do
		if part.kind ~= "bag" and part.kind ~= "dig_site" and #who < 24 then
			table.insert(who, `{part.name} ({part.object}): {string.gsub(part.kind, "_", " ")}{if part.template then ", kept to be copied" else ""}`)
		end
	end
	if #who > 0 then
		table.insert(lines, `Parts: {table.concat(who, "; ")}.`)
	end
	for _, row in problems do
		table.insert(lines, `{row.kind}: {row.says}`)
	end
	table.insert(lines, Steps.words(steps))

	local next_step = Steps.next(steps)
	local shown = {}
	local kept = Hud.kept(World.hud())
	for _, part in Hud.PARTS do
		if kept and kept.parts[part] then
			table.insert(shown, PART_NAMES[part])
		end
	end
	local ready = {}
	for _, step in steps do
		ready[step.id] = step.done
	end
	return {
		says = table.concat(lines, "\n"),
		steps = steps,
		next = if next_step then next_step.id else "play",
		ready = ready,
		flat = read.flat,
		blocks = read.blocks ~= nil,
		land = not read.flat and read.blocks == nil,
		begun = begun,
		place = place,
		layers = if begun then Figures.layers(figures) else "",
		problems = problems,
		on_screen = if #shown > 0 then `On screen now: {Kit.join(shown)}.` else "",
		clear = #problems == 0,
	}
end
