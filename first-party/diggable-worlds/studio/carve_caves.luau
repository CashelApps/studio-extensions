-- Carves caves into the land: rooms joined by winding tunnels, broken
-- pockets, or long halls worn by water, with ways in from the surface.
local Earth = require("./earth")
local Kit = require("./kit")
local World = require("./world")

local WORDS = {
	rooms = "rooms joined by winding tunnels",
	broken = "broken pockets and cracks",
	worn = "long halls worn by water",
}

function run(input)
	local arguments = input.arguments or {}
	local land = World.need_land(Kit.given(arguments, "land"))
	local stroke, way = Earth.caves(arguments, land)
	local area = stroke.area
	local answer = studio.sculpt_terrain({
		terrain = land.id,
		reason = `Carve caves into {land.name}`,
		strokes = { stroke },
	})
	local done = answer.strokes and answer.strokes[1]
	if not done or done.status ~= "applied" then
		Kit.stop(`The caves couldn't be carved{if done and done.says then `: {done.says}` else ". Try fewer metres across, or not as deep."}`)
	end
	return {
		says = `Carved {WORDS[way]} into {land.name}, {Kit.figure(area[2][1] - area[1][1])} by {Kit.figure(area[2][2] - area[1][2])} m and {Kit.figure(stroke.depth)} m deep, with {Kit.count(stroke.ways_in, "way")} in from the surface. Their walls show the layers and ore they cut through. See them with see_inside.`,
	}
end
