-- Carves caves into the land: rooms joined by winding tunnels, broken
-- pockets, or long halls worn by water, with ways in from the surface.
local Kit = require("./kit")
local World = require("./world")

local WAYS = { rooms = "noise", broken = "cells", worn = "karst" }
local WORDS = {
	rooms = "rooms joined by winding tunnels",
	broken = "broken pockets and cracks",
	worn = "long halls worn by water",
}

function run(input)
	local arguments = input.arguments or {}
	local land = World.need_land(Kit.given(arguments, "land"))
	local way = Kit.pick(arguments, "caves_way", { "rooms", "broken", "worn" }, "rooms")
	local half = { land.size[1] / 2 - 2, land.size[2] / 2 - 2 }
	local at = { 0, 0 }
	local near = Kit.given(arguments, "caves_near")
	if near then
		local thing = World.thing(near)
		at = { thing.position[1] - land.position[1], thing.position[3] - land.position[3] }
		if math.abs(at[1]) > half[1] or math.abs(at[2]) > half[2] then
			Kit.stop(`{thing.name} doesn't stand on {land.name}.`)
		end
	end
	-- Caves over the whole of a big land are many to carve and few to find.
	local wide = Kit.number(arguments, "caves_across", 10, 400) or 100
	local reach = wide / 2
	local deep = Kit.number(arguments, "caves_deep", 6, 200) or 30
	local area = {
		{ math.max(at[1] - reach, -half[1]), math.max(at[2] - reach, -half[2]) },
		{ math.min(at[1] + reach, half[1]), math.min(at[2] + reach, half[2]) },
	}
	local stroke = {
		stroke = "caves",
		area = area,
		depth = deep,
		roof = Kit.number(arguments, "caves_roof", 1, 50) or 4,
		way = WAYS[way],
		seed = Kit.whole(arguments, "caves_seed", 0, 1000000) or 1,
		open = (Kit.number(arguments, "caves_open", 2, 80) or 30) / 100,
		room = Kit.number(arguments, "caves_room", 3, 40) or 8,
		ways_in = Kit.whole(arguments, "caves_ways_in", 0, 64) or 3,
	}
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
		says = `Carved {WORDS[way]} into {land.name}, {Kit.figure(area[2][1] - area[1][1])} by {Kit.figure(area[2][2] - area[1][2])} m and {Kit.figure(deep)} m deep, with {Kit.count(stroke.ways_in, "way")} in from the surface. Their walls show the layers and ore they cut through. See them with see_inside.`,
	}
end
