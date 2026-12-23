-- The way from an empty game to one about digging, a step at a time, and
-- which of them the open game has.
local Hud = require("./hud")
local Kit = require("./kit")
local World = require("./world")

local Steps = {}

--- The steps of the open game, as `read` (`World.read`'s answer) has it,
--- with everything in `made` counted as there: {id, title, done, note,
--- tool}.
function Steps.of(read, made: { [string]: boolean }?)
	made = made or {}
	local flat = read.flat
	local land = read.land
	local diggers, players = 0, World.players()
	for _, part in World.parts("digger") do
		diggers += 1
	end
	local shops = #World.parts("depot")
	local out = {}
	local function add(id, title, has, yes, no, tool)
		local done = made[id] == true or has
		table.insert(out, { id = id, title = title, done = done, note = if done then yes else no, tool = tool })
	end
	if flat then
		add("land", "A mine", read.mine ~= nil, "The game has a flat mine to dig.", "A flat game digs a mine made of blocks.", "make_flat_mine")
	elseif read.blocks then
		add("land", "A world of blocks", true, `The game's world is made of blocks {Kit.figure(read.blocks.size)} m wide.`, "", "set_up")
	else
		add(
			"land",
			"Land to dig",
			land ~= nil and not land.endless,
			if land then `{land.name}, {Kit.figure(land.size[1])} by {Kit.figure(land.size[2])} m.` else "The game has land.",
			if land and land.endless
				then `{land.name} is endless land, which can't be dug. Add a piece of land for the diggable place.`
				else "A piece of land players walk on and dig into.",
			"shape_land"
		)
	end
	add(
		"ground",
		"Layers and ore",
		read.layers ~= "" or read.veins ~= "" or read.blocks ~= nil and read.blocks.which ~= "",
		if read.blocks then "Each block is a kind of ground." else "Something waits under the surface.",
		"What players find as they go down.",
		"use_world"
	)
	add(
		"rules",
		"Rules, tools and bags",
		read.site ~= nil,
		"Every ground gives something to sell.",
		"What each ground gives, and what digs it.",
		"use_world"
	)
	add(
		"digger",
		"Someone who digs",
		diggers > 0,
		if diggers > 1 then `{diggers} things dig.` else "The player digs.",
		if #players == 0
			then "The game has no player yet: add one, then make them dig."
			else "Give the player tools and a bag.",
		"make_digger"
	)
	add(
		"shop",
		"Somewhere to sell",
		shops > 0,
		"Players sell what they dig and buy better tools.",
		"Buys what players dig. Leave it out if you like.",
		"make_shop"
	)
	add(
		"hud",
		"Digging on screen",
		Hud.has(World.hud()),
		"The bag, the tools and the shop show on screen.",
		"The bag filling up, the tool in hand, and the shop's buttons.",
		"add_dig_hud"
	)
	return out
end

--- The first step still to do, or nil.
function Steps.next(steps)
	for _, step in steps do
		if not step.done then
			return step
		end
	end
	return nil
end

--- "Next: Make a digger." for the end of an answer, or that it's ready.
function Steps.words(steps): string
	local step = Steps.next(steps)
	if step == nil then
		return "Everything a digging game needs is there: play it."
	end
	return `Next: {string.lower(string.sub(step.title, 1, 1))}{string.sub(step.title, 2)} (the {step.tool} tool). {step.note}`
end

return Steps
