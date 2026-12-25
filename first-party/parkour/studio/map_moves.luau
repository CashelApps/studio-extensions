-- The map-moves tool: everywhere a character can go from where it starts,
-- coloured by the least it takes to get there, and what is just out of its
-- reach with by how much. It changes nothing in the game; show_reach lays
-- the same map over the level itself.
local kit = require("./shared")
local world = require("./world")

local max, floor = math.max, math.floor
local LEFT, WAYS = world.LEFT, world.WAYS

local m, spot, named = world.metres, world.spot, world.named

function run(input)
	local args = input.arguments or {}
	local map = world.map(input)
	local ask, names = map.ask, world.names()

	-- What each cell shows: its highest foothold's place.
	local shown = {}
	for c, column in map.columns do
		local best
		for _, a in column do
			if not best or map.y[a] > map.y[best] then
				best = a
			end
		end
		if best then
			shown[c] = map.place[best].way or LEFT
		end
	end
	local cells, counts = 0, {}
	for _, way in shown do
		counts[way] = (counts[way] or 0) + 1
		cells += 1
	end

	local misses = world.misses(map, names)

	-- In words.
	local gets = { "walking" }
	for way = 2, LEFT - 1 do
		if counts[way] then
			table.insert(gets, WAYS[way].many)
		end
	end
	local share = if cells > 0 then 1 - (counts[LEFT] or 0) / cells else 1
	local who = map.object.name
	local part = if counts[LEFT] then `to {math.min(99, floor(share * 100 + 0.5))}% of` else "everywhere in"
	local says = `{if map.from then `From {map.from.name}, {who}` else who} can get {part} the {m(map.across * ask.cell)} by {m(map.down * ask.cell)} around it`
	says ..= if #gets > 1 then `, by {kit.join(gets)}.` else ", all of it by walking."
	local close = 0
	for _, one in misses do
		close += if one.close then 1 else 0
	end
	if #misses > 0 then
		says ..= ` {#map.missed} {if #map.missed == 1 then "place is" else "places are"} {if close == #map.missed then "just " else ""}out of reach{if close > 0 and close < #map.missed then `, {close} of them only just` else ""}.`
	end

	local round = kit.round(map.scene)
	if round then
		says ..= ` {round}`
	end

	local key = {}
	for way = 1, LEFT do
		if counts[way] then
			table.insert(key, { name = WAYS[way].name, tone = WAYS[way].tone, share = `{max(1, floor(counts[way] / cells * 100 + 0.5))}%` })
		end
	end
	kit.show({
		who = map.object.id,
		map_old = "", map_says = says, map_misses = misses, map_missed = #misses, map_key = key,
	})

	-- For the assistant: each miss with the call that makes a way to it.
	local places = {}
	for i, place in map.reached do
		if i > 40 then
			break
		end
		table.insert(places, {
			on = named(names, map, place.feet[1]),
			way = WAYS[place.way].one,
			at = spot(map, place.by and place.by.b or map.start),
			from = place.by and spot(map, place.by.a) or nil,
			area = floor(place.area + 0.5),
		})
	end
	local more = {}
	for i, one in misses do
		if i > 6 then
			break
		end
		table.insert(more, `{one.title} at {table.concat(one.to, ", ")}: {string.lower(string.sub(one.why, 1, 1))}{string.sub(one.why, 2, -2)}`
			.. (if one.from then ` (make_way from [{table.concat(one.from, ", ")}] to [{table.concat(one.to, ", ")}])` else ""))
	end
	return {
		object = map.object.id, share = share, places = places, missed = misses, cell = ask.cell,
		says = says .. (if #more > 0 then ` Out of reach: {table.concat(more, "; ")}.` else ""),
	}
end
