-- Adds land to dig, or shapes the land there is: flat, hills, mountains or
-- a plateau. The ground under players, shops and the kit's other things
-- stays level at the height they stand at.
local Build = require("./build")
local Earth = require("./earth")
local Kit = require("./kit")
local World = require("./world")

local WORDS = { flat = "flat ground", hills = "hills", mountains = "mountains", plateau = "a plateau" }

function run(input)
	local arguments = input.arguments or {}
	if World.flat() then
		Kit.stop("This is a flat (2D) game, so it has no land. Make a flat mine instead: it has the same layers and ore.")
	end
	local shape = Kit.pick(arguments, "shape", Earth.SHAPES, "flat")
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
	local strokes, high, places = Earth.shape(arguments, land)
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
			.. `. {if places > 0 then `The ground stays level at {Kit.count(places, "place")} where players, shops and diggers stand. ` else ""}`
			.. "Look at the land: anything else that stood on it may now float or be buried. Caves carved before are filled in where the ground was flattened.",
		land = land.id,
	}
end
