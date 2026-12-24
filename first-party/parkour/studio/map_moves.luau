-- The map-moves tool: everywhere a character can go from where it starts,
-- coloured by the least it takes to get there, and what is just out of its
-- reach with by how much. It changes nothing in the game; the popup draws
-- what it finds.
local kit = require("./shared")
local world = require("./world")

local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local LEFT = 8
-- How each way is told and drawn: its name, its colour, its outline, the word
-- on an arrow and the words for many of it.
local WAYS = {
	{ "Walk", "grey-soft", "grey", "walk", "walking" },
	{ "Jump", "green-soft", "green", "jump", "jumps" },
	{ "Vault", "yellow-soft", "yellow", "vault", "vaults" },
	{ "Slide and jump", "blue-soft", "blue", "slide jump", "slide jumps" },
	{ "Wall run or climb", "purple-soft", "purple", "wall", "wall runs and climbs" },
	{ "Zipline or rail", "blue", "blue", "line", "ziplines and rails" },
	{ "Rope", "yellow", "yellow", "rope", "its rope" },
	{ "Out of reach", "red-soft", "red", "out of reach", "nothing it has" },
}
local TONES = { "grey", "green", "yellow", "blue", "purple", "blue", "yellow", "red" }

local function m(n)
	return `{kit.figure(n, 1)} m`
end

local function spot(map, a)
	local function r(n)
		return floor(n * 100 + 0.5) / 100
	end
	return { r(map.x[a]), r(map.y[a]), r(map.z[a]) }
end

-- What a place is called: the object it is on.
local function named(names, map, a)
	local id = map.over[a]
	return names[id] or id
end

-- Why a place is out of reach, in words, how far off it is in a few of them,
-- and in metres when that can be said.
local function missing(map, one)
	local near = one.near
	if not near then
		return "Something stands in the way of every jump to it.", "Blocked"
	end
	local rise = map.y[near.b] - map.y[near.a]
	local far = map:furthest(rise)
	local level = if rise > 0.3 then ` and {m(rise)} up` elseif rise < -0.3 then ` and {m(-rise)} down` else ""
	if near.high > 0 then
		local bare = near.most < map.r.edge_up and map.t.wall_run and map.t.wall_climb > 0 and near.gap <= map.ask.cell * 1.05
		return `It is {m(rise)} above the nearest place to stand, and {m(near.most)} is as high as it gets there{if bare then ", with no wall to climb" else ""}.`,
			`{m(near.high)} too high`, near.high
	elseif far and near.gap > far then
		return `It is {m(near.gap)} away{level}, and {m(far)} is as far as it gets there.`, `{m(near.gap - far)} too far`, near.gap - far
	end
	return `It is {m(near.gap)} away{level}, near enough, but something is in the way.`, "Blocked"
end

function run(input)
	local args = input.arguments or {}
	local map = world.map(input)
	local names = {}
	for _, one in kit.objects({ limit = 200 }) do
		names[one.id] = one.name
	end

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

	-- What is left, the nearest first.
	local misses = {}
	for i, one in map.missed do
		if i > 12 then
			break
		end
		local why, by, short = missing(map, one)
		local near = one.near
		local top = near and near.b or one.place.feet[1]
		table.insert(misses, {
			id = `m{i}`,
			number = tostring(i),
			title = named(names, map, top),
			why = why,
			by = by,
			close = short ~= nil and short <= map.me.tall,
			from = if near then spot(map, near.a) else nil,
			to = spot(map, top),
			object = map.over[top],
			fixable = near ~= nil,
			area = floor(one.place.area + 0.5),
		})
	end

	-- The picture, in cells of `U` board pixels.
	local U = max(8, floor(min(880 / map.across, 620 / map.down)))
	local wide, high = map.across * U, map.down * U
	local ask = map.ask
	local function px(x)
		return floor((x - ask.x0) / ask.cell * U + 0.5)
	end
	local function py(z)
		return floor((z - ask.z0) / ask.cell * U + 0.5)
	end
	local items = {}
	local steps, points = { { step = "rect", x = 0, y = 0, w = wide, h = high, r = 0, fill = "surface", stroke = "border", width = 1 } }, 0
	local function flush()
		if #steps > 0 and #items < 20 then
			table.insert(items, { id = `map-{#items + 1}`, kind = "drawing", x = 0, y = 0, w = wide, h = high,
				draw = { w = wide, h = high, steps = steps } })
		end
		steps, points = {}, 0
	end
	for way = 1, LEFT do
		if counts[way] then
			local path = {}
			for _, loop in map:outline(function(c)
				return shown[c] == way
			end) do
				if points + #loop + 1 > 960 then
					if #path > 0 then
						table.insert(steps, { step = "path", d = path, fill = WAYS[way][2], stroke = WAYS[way][3], width = 1.5, opacity = if way == 6 or way == 7 then 0.55 else 1, dashed = way == LEFT or nil })
					end
					flush()
					path = {}
				end
				if #loop < 900 then
					for k, corner in loop do
						table.insert(path, { if k == 1 then "M" else "L", corner[1] * U, corner[2] * U })
					end
					table.insert(path, { "Z" })
					points += #loop + 1
				end
			end
			if #path > 0 then
				table.insert(steps, { step = "path", d = path, fill = WAYS[way][2], stroke = WAYS[way][3], width = 1.5, opacity = if way == 6 or way == 7 then 0.55 else 1, dashed = way == LEFT or nil })
			end
		end
	end
	-- What stands between two places to stand and is too thin to have one of
	-- its own: a wall, a fence.
	flush()
	local walls = {}
	for i, pair in map.blocked do
		if i > 300 then
			break
		end
		local x, y = (px(map.x[pair[1]]) + px(map.x[pair[2]])) / 2, (py(map.z[pair[1]]) + py(map.z[pair[2]])) / 2
		local along = abs(map.x[pair[1]] - map.x[pair[2]]) > abs(map.z[pair[1]] - map.z[pair[2]])
		table.insert(walls, { "M", if along then x else x - U / 2, if along then y - U / 2 else y })
		table.insert(walls, { "L", if along then x else x + U / 2, if along then y + U / 2 else y })
	end
	if #walls > 0 then
		table.insert(steps, { step = "path", d = walls, stroke = "muted", width = 4 })
	end
	-- The lines, the grapple points and where it starts.
	for i, line in ask.lines do
		if i > 40 then
			break
		end
		table.insert(steps, { step = "line", x1 = px(line.ax), y1 = py(line.az), x2 = px(line.bx), y2 = py(line.bz),
			stroke = "text", width = if line.kind == "rail" then 5 else 2.5 })
		table.insert(steps, { step = "circle", x = px(line.ax), y = py(line.az), r = 4, fill = "text" })
		table.insert(steps, { step = "circle", x = px(line.bx), y = py(line.bz), r = 4, fill = "text" })
	end
	for i, hook in ask.hooks do
		if i > 30 then
			break
		end
		table.insert(steps, { step = "circle", x = px(hook.x), y = py(hook.z), r = 6, fill = "yellow", stroke = "text", width = 1.5 })
	end
	local sx, sy = px(ask.start[1]), py(ask.start[3])
	table.insert(steps, { step = "circle", x = sx, y = sy, r = 11, fill = "accent" })
	table.insert(steps, { step = "circle", x = sx, y = sy, r = 4, fill = "surface" })
	table.insert(steps, { step = "text", x = sx, y = sy - 17, text = "Starts here", size = "body", align = "middle", fill = "text" })
	-- How high each place is.
	local ground = map.place[map.start]
	local placed = 0
	local big = {}
	for _, place in map.all do
		if place ~= ground and place.area >= 3 * ask.cell * ask.cell then
			table.insert(big, place)
		end
	end
	table.sort(big, function(one, other)
		return if one.area ~= other.area then one.area > other.area else one.id < other.id
	end)
	for _, place in big do
		if placed >= 60 then
			break
		end
		placed += 1
		-- Beside a place too small to hold it, where an arrow lands.
		local room = (place.area ^ 0.5) / ask.cell * U
		local small = room < 60
		table.insert(steps, { step = "text", x = px(place.x) + if small then room / 2 + 12 else 0, y = py(place.z) + 4,
			align = if small then "start" else "middle", size = "label", fill = "text",
			text = `{kit.figure(place.y - ground.y, 1)} m` })
	end
	-- Each one out of reach by its number in the list.
	for i, one in misses do
		local place = map.missed[i].place
		local x, y = px(place.x), py(place.z) - 19
		table.insert(steps, { step = "circle", x = x, y = y, r = 10, fill = "red" })
		table.insert(steps, { step = "text", x = x, y = y + 4, text = tostring(i), size = "label", align = "middle", fill = "surface" })
	end
	flush()
	-- The way into each place, from where it leaves to where it lands.
	local arrows, told = 0, 0
	for _, place in map.reached do
		local by = place.by
		if by and (place.last or 1) > 1 and arrows < 70 then
			local ax, ay, bx, by2 = px(map.x[by.a]), py(map.z[by.a]), px(map.x[by.b]), py(map.z[by.b])
			local long = (ax - bx) ^ 2 + (ay - by2) ^ 2
			if long > 100 then
				arrows += 1
				-- A hop onto what is beside it says enough by its colour.
				local tell = long > 3600 and told < 24
				told += if tell then 1 else 0
				table.insert(items, { id = `way-{arrows}`, kind = "arrow", from = { x = ax, y = ay }, to = { x = bx, y = by2 },
					tone = TONES[place.last], text = if tell then WAYS[place.last][4] else nil })
			end
		end
	end

	-- In words.
	local gets = { "walking" }
	for way = 2, LEFT - 1 do
		if counts[way] then
			table.insert(gets, WAYS[way][5])
		end
	end
	local share = if cells > 0 then 1 - (counts[LEFT] or 0) / cells else 1
	local who = map.object.name
	local says = `{if map.from then `From {map.from.name}, {who}` else who} can get to {floor(share * 100 + 0.5)}% of the {m(map.across * ask.cell)} by {m(map.down * ask.cell)} around it`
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
			table.insert(key, { name = WAYS[way][1], tone = if TONES[way] == "grey" then "neutral" else TONES[way], share = `{max(1, floor(counts[way] / cells * 100 + 0.5))}%` })
		end
	end
	kit.show({
		who = map.object.id,
		map_old = "", map_says = says, map_items = items, map_misses = misses, map_missed = #misses,
		map_key = key, map_view = { fit = true, request = tostring(map.rays) },
	})

	-- For the assistant: each miss with the call that makes a way to it.
	local places = {}
	for i, place in map.reached do
		if i > 40 then
			break
		end
		table.insert(places, {
			on = named(names, map, place.feet[1]),
			way = WAYS[place.way][4],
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
