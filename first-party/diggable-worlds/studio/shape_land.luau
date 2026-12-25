-- Adds land to dig, or shapes the land there is: flat, hills, mountains or
-- a plateau. The ground under players, shops and the kit's other things
-- stays level at the height they stand at.
local Build = require("./build")
local Kit = require("./kit")
local World = require("./world")

local SHAPES = { "flat", "hills", "mountains", "plateau" }
local WORDS = { flat = "flat ground", hills = "hills", mountains = "mountains", plateau = "a plateau" }
-- How high and how wide each is until someone says otherwise.
local STARTS = { hills = { 14, 70 }, mountains = { 60, 160 }, plateau = { 12, 60 } }
-- How far around a thing that stands on the land its ground is kept, and
-- how many such things there can be.
local KEPT, MOST_KEPT = 14, 13

-- The strokes that make `shape`, `high` metres high and `wide` metres from
-- one top to the next.
local function shaped(shape: string, high: number, wide: number, seed: number)
	local strokes = { { stroke = "flatten", all = true, height = 0 } }
	if shape == "hills" then
		table.insert(strokes, { stroke = "hills", all = true, height = high, size = wide, seed = seed })
	elseif shape == "mountains" then
		table.insert(strokes, { stroke = "mountains", all = true, height = high, size = wide, seed = seed })
	elseif shape == "plateau" then
		table.insert(strokes, { stroke = "plateau", at = { 0, 0 }, radius = wide, height = high, sides = 55 })
	end
	return strokes
end

-- The strokes that keep the ground under what stands on `land` where it is,
-- on land shaped up to `high` metres.
local function level(land, high)
	local at, points = {}, {}
	local function keep(position)
		local x, z = position[1] - land.position[1], position[3] - land.position[3]
		if math.abs(x) > land.size[1] / 2 or math.abs(z) > land.size[2] / 2 or #points >= MOST_KEPT then
			return
		end
		for _, other in points do
			if math.abs(other[1] - x) + math.abs(other[2] - z) < KEPT / 4 then
				return
			end
		end
		table.insert(points, { x, z })
	end
	for _, player in World.players() do
		keep(player.position)
	end
	for _, part in World.parts() do
		if not part.template and part.kind ~= "dig_site" and part.object ~= land.id then
			keep(part.position)
		end
	end
	if #points > 0 then
		local heights = World.heights(land, points)
		for i, point in points do
			table.insert(at, {
				stroke = "flatten",
				at = point,
				-- Level for its middle, then an even way up to the hills.
				radius = math.max(KEPT, high * 0.7),
				height = (heights[i] or land.position[2]) - land.position[2],
			})
		end
	end
	return at
end

function run(input)
	local arguments = input.arguments or {}
	if World.flat() then
		Kit.stop("This is a flat (2D) game, so it has no land. Make a flat mine instead: it has the same layers and ore.")
	end
	local shape = Kit.pick(arguments, "shape", SHAPES, "flat")
	local asked = Kit.given(arguments, "land")
	local land = if Kit.yes(arguments, "add") then nil else World.land(asked)
	if land and land.endless then
		if asked then
			Kit.stop(`{land.name} is endless land, which can't be dug. {World.ENDLESS}`)
		end
		land = nil
	end
	if land == nil and World.blocks() and not Kit.yes(arguments, "add") then
		Kit.stop(`{World.BLOCKS} To lay a piece of land beside the blocks, give add.`)
	end
	if land == nil then
		local size = Kit.number(arguments, "land_size", 10, 2000) or 200
		local deep = Kit.number(arguments, "land_deep", 5, 500) or 40
		local edits = {}
		local made, note = Build.land(edits, size, deep)
		World.apply(edits, "Add land to dig")
		return {
			says = `Added {made.name} ({made.id}), {Kit.figure(size)} m across and flat, under where the player stands.`
				.. (if note then " " .. note else "")
				.. (if shape == "flat" then "" else ` Call shape_land again to make it {WORDS[shape]}.`)
				.. " Next, put layers and ore in it with use_world or set_ground.",
			land = made.id,
		}
	end
	local start = STARTS[shape] or { 0, 0 }
	local high = Kit.number(arguments, "shape_height", 0, 500) or start[1]
	local wide = Kit.number(arguments, "shape_size", 4, 1000) or start[2]
	local seed = Kit.whole(arguments, "shape_seed", 0, 1000000) or 1
	local strokes = shaped(shape, high, wide, seed)
	local places = level(land, high)
	for _, stroke in places do
		table.insert(strokes, stroke)
	end
	local answer = studio.sculpt_terrain({
		terrain = land.id,
		reason = `Shape {land.name}: {WORDS[shape]}`,
		strokes = strokes,
	})
	if answer.stopped then
		Kit.stop(`The land couldn't be shaped: {answer.stopped}`)
	end
	if answer.held == 0 then
		return { says = `{land.name} already is {WORDS[shape]}, so nothing changed.`, land = land.id }
	end
	local edits = {}
	Build.detail(edits, World.closest(answer.spacing))
	if #edits > 0 then
		World.apply(edits, "Tell the digging rules how fine the land is")
	end
	return {
		says = `{land.name} is now {WORDS[shape]}`
			.. (if shape == "flat" then "" else `, up to {Kit.figure(high)} m high`)
			.. `. {if #places > 0 then `The ground stays level at {Kit.count(#places, "place")} where players, shops and diggers stand. ` else ""}`
			.. "Look at the land: anything else that stood on it may now float or be buried. Caves carved before are filled in where the ground was flattened.",
		land = land.id,
	}
end
