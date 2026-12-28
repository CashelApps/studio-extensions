-- What the kit does to the land itself, as the strokes `sculpt_terrain`
-- takes: the hills on top, the caves inside and the ground it covers it
-- in. The tools that change the land and the live views that show it first
-- both make their strokes here, so what a person sees is what they get.
local Kit = require("./kit")
local World = require("./world")

local Earth = {}

Earth.SHAPES = { "flat", "hills", "mountains", "plateau" }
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
-- at no more than `most` places, on land shaped up to `high` metres.
local function level(land, high, most)
	local at, points = {}, {}
	local function keep(position)
		local x, z = position[1] - land.position[1], position[3] - land.position[3]
		if math.abs(x) > land.size[1] / 2 or math.abs(z) > land.size[2] / 2 or #points >= most then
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

--- The strokes that give `land` the shape `arguments` ask for, how high it
--- goes, and how many places under players, shops and diggers it keeps
--- level: `most` of them at most.
function Earth.shape(arguments, land, most: number?)
	local shape = Kit.pick(arguments, "shape", Earth.SHAPES, "flat")
	local start = STARTS[shape] or { 0, 0 }
	local high = Kit.number(arguments, "shape_height", 0, 500) or start[1]
	local wide = Kit.number(arguments, "shape_size", 4, 1000) or start[2]
	local seed = Kit.whole(arguments, "shape_seed", 0, 1000000) or 1
	local strokes, places = shaped(shape, high, wide, seed), level(land, high, most or MOST_KEPT)
	Kit.add(strokes, places)
	return strokes, high, #places
end

local WAYS = { rooms = "noise", broken = "cells", worn = "karst" }

--- The stroke that carves the caves `arguments` ask for into `land`, and
--- their kind: "rooms", "broken" or "worn".
function Earth.caves(arguments, land)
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
	return stroke, way
end

--- The stroke that covers all of the land in `ground`.
function Earth.cover(ground: string)
	return { stroke = "paint", all = true, material = ground }
end

--- Whether giving the land of `read` the ground `surface` on top covers all
--- of it: land in several grounds was painted so, and keeps them.
function Earth.covers(read, surface: string): boolean
	local surveyed = read.surveyed
	return surveyed ~= nil and surveyed.kinds == 1 and surveyed.surface ~= surface
end

return Earth
