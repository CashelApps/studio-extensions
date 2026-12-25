-- A map of a game's crowds seen from above: one drawing of the ground with
-- every crowd's place on it, and a small card for each crowd. It works in
-- plain metres and answers plain shapes in whole pixels, for any board or
-- canvas to draw.

local paths = require("./paths")

local map = {}

-- How big the drawing may be, in pixels, and how close it ever looks.
map.WIDE, map.HIGH, map.CLOSEST = 1600, 1000, 14
-- A crowd's card.
map.CARD = { 176, 48 }

local TONES = { streets = "blue", area = "green", route = "purple", stand = "yellow" }
local ICONS = { streets = "footsteps", area = "users", route = "route", stand = "trophy" }
map.ICONS = ICONS

-- The start of `name`, at most `most` bytes of it, with no letter cut in two.
local function short(name, most)
	if #name <= most then
		return name
	end
	local past = most + 1
	while past > 1 and bit32.band(string.byte(name, past), 0xC0) == 0x80 do
		past -= 1
	end
	return string.sub(name, 1, past - 1)
end

local function whole(n)
	return math.floor(n + 0.5)
end

-- The four corners of a place `across` by `along`, turned `turn` degrees
-- to the left. A stand lies behind the line it stands on.
local function corners(at, across, along, turn, behind)
	local s, c = math.sin(math.rad(turn)), math.cos(math.rad(turn))
	local near, far = -along / 2, along / 2
	if behind then
		near, far = 0, along
	end
	local out = {}
	for _, corner in ipairs({ { -across / 2, near }, { across / 2, near }, { across / 2, far }, { -across / 2, far } }) do
		local right, back = corner[1], corner[2]
		table.insert(out, { at[1] + right * c + back * s, 0, at[3] - right * s + back * c })
	end
	return out
end

-- A crowd's place as { points, closed }, or nil where it is everywhere.
local function outline(crowd)
	if crowd.place == "route" then
		return { points = crowd.points, closed = crowd.round }
	elseif crowd.size == nil then
		return nil
	end
	return { points = corners(crowd.at, crowd.size[1], crowd.size[3], crowd.turn, crowd.place == "stand"), closed = true }
end

-- The length of a scale bar that suits a map: 1, 2 or 5 and some noughts.
local function bar(metres)
	local step = 1
	while true do
		for _, times in ipairs({ 1, 2, 5 }) do
			if step * times >= metres then
				return step * times
			end
		end
		step *= 10
	end
end

-- Draws `crowds`, `stops`, `roads` and `blocks`. Answers the map's items
-- and cards, or nil when there is no crowd to show.
function map.draw(crowds, stops, roads, blocks)
	if #crowds == 0 then
		return nil
	end
	local places, seen = {}, {}
	for i, crowd in ipairs(crowds) do
		local place = outline(crowd)
		places[i] = place
		for _, point in ipairs(place and place.points or { crowd.at }) do
			table.insert(seen, point)
		end
	end
	for _, stop in ipairs(stops) do
		table.insert(seen, stop.at)
	end
	-- A crowd that fills every street is as wide as the roads are.
	for i, crowd in ipairs(crowds) do
		if places[i] == nil then
			for _, road in ipairs(roads) do
				for _, point in ipairs(road.points) do
					table.insert(seen, point)
				end
			end
			break
		end
	end
	local middle, spread = paths.box(seen)
	local wide, high = math.max(40, spread[1] * 1.15 + 12), math.max(26, spread[2] * 1.15 + 12)
	local scale = math.min(map.WIDE / wide, map.HIGH / high, map.CLOSEST)
	local w, h = whole(wide * scale), whole(high * scale)
	local left, top = middle[1] - wide / 2, middle[3] - high / 2
	local function at(point)
		return { whole((point[1] - left) * scale), whole((point[3] - top) * scale) }
	end
	local function on(point)
		return point[1] >= left and point[1] <= left + wide and point[3] >= top and point[3] <= top + high
	end
	-- Each line's points on the map, and room for them: a drawing has only
	-- so many steps and points.
	local steps, points_left = {}, 900
	local function line(points, closed, look)
		if #points < 2 or #steps >= 180 or #points > points_left then
			return
		end
		points_left -= #points
		local out = {}
		for _, point in ipairs(points) do
			table.insert(out, at(point))
		end
		look.step, look.points, look.closed = "polyline", out, closed or false
		table.insert(steps, look)
	end

	table.insert(steps, { step = "rect", x = 0, y = 0, w = w, h = h, r = 12, fill = "surface", stroke = "border" })
	-- The biggest things standing about, then the roads, then the people.
	local near = {}
	for _, block in ipairs(blocks) do
		if on(block.at) then
			table.insert(near, block)
		end
	end
	table.sort(near, function(a, b)
		local one, two = a.across * a.along, b.across * b.along
		if one ~= two then
			return one > two
		end
		return if a.at[1] ~= b.at[1] then a.at[1] < b.at[1] else a.at[3] < b.at[3]
	end)
	for i, block in ipairs(near) do
		-- What lies under the whole map is its ground.
		if i <= 60 and not (block.across > wide and block.along > high) then
			line(corners(block.at, block.across, block.along, block.turn), true, { fill = "grey-soft" })
		end
	end
	for i, road in ipairs(roads) do
		local touches = false
		for _, point in ipairs(road.points) do
			touches = touches or on(point)
		end
		if i <= 60 and touches then
			line(road.points, road.round, { stroke = "border", width = math.clamp(whole(7 * scale), 3, 60) })
		end
	end

	local cards, taken = {}, {}
	for i, crowd in ipairs(crowds) do
		local tone, place = TONES[crowd.place] or "grey", places[i]
		if place and crowd.place == "route" then
			line(place.points, place.closed, { stroke = tone .. "-soft", width = math.clamp(whole(crowd.width * scale), 4, 80) })
			line(place.points, place.closed, { stroke = tone, width = 2, dashed = true })
		elseif place then
			line(place.points, true, { fill = tone .. "-soft", stroke = tone, width = 2 })
			if crowd.place == "stand" then
				-- Its front row, where they look from.
				line({ place.points[1], place.points[2] }, false, { stroke = tone, width = 6 })
			end
		end
		local spot = at(if place and #place.points > 0 then (paths.box(place.points)) else middle)
		local x = math.clamp(spot[1] - map.CARD[1] / 2, 8, math.max(8, w - map.CARD[1] - 8))
		local y = math.clamp(spot[2] - map.CARD[2] / 2, 8, math.max(8, h - map.CARD[2] - 8))
		-- Cards stand clear of one another, lower down where they must.
		local moved = true
		while moved do
			moved = false
			for _, card in ipairs(taken) do
				if math.abs(card[1] - x) < map.CARD[1] + 8 and math.abs(card[2] - y) < map.CARD[2] + 8 then
					y = card[2] + map.CARD[2] + 8
					moved = true
				end
			end
		end
		table.insert(taken, { x, y })
		table.insert(cards, {
			id = crowd.id,
			look = "row",
			title = short(crowd.name, 60),
			value = crowd.people,
			icon = ICONS[crowd.place],
			position = { x = whole(x), y = whole(y) },
		})
	end
	for i, stop in ipairs(stops) do
		if i <= 40 and #steps < 194 and on(stop.at) then
			local spot = at(stop.at)
			table.insert(steps, { step = "circle", x = spot[1], y = spot[2], r = 6, fill = "red", stroke = "surface", width = 2 })
		end
	end

	-- How long a stretch of ground is.
	local metres = bar(90 / scale)
	local long = whole(metres * scale)
	table.insert(steps, { step = "line", x1 = 20, y1 = h - 20, x2 = 20 + long, y2 = h - 20, stroke = "text", width = 3 })
	table.insert(steps, { step = "text", x = 20, y = h - 30, text = string.format("%d m", metres), size = "label" })
	return {
		{ id = "ground", kind = "drawing", x = 0, y = 0, w = w, h = h, text = "Map of the crowds", draw = { w = w, h = h, steps = steps } },
	}, cards
end

return map
