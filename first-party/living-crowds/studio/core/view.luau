-- Where a live view of the game looks to show its crowds, and what is
-- drawn over it: each crowd's place outlined on the ground with its name
-- and how many people it has, the places they stop at, and the homes and
-- workplaces of a town. It works in plain metres and answers plain data,
-- for any engine's view to show.

local paths = require("./paths")
local say = require("./say")

local view = {}

-- An icon for each kind of place, in lists of crowds.
view.ICONS = { streets = "footsteps", area = "users", route = "route", stand = "trophy" }

local COLOURS = { streets = "#4d9fff", area = "#3ddc84", route = "#b98cff", stand = "#ffd23d" }
local CHOSEN, QUIET, STOP = "#ffffff", "66", "#ff6b5e"
local PARTS = {
	{ id = "home", word = "home", colour = "#4d9fff" },
	{ id = "work", word = "work", colour = "#ffb03d" },
	{ id = "out", word = "to go", colour = "#3ddc84" },
	{ id = "eat", word = "to eat", colour = "#ff7ab8" },
}

-- The most a view draws: lines are what a big town runs out of first.
local LINES, LABELS, STOPS = 150, 40, 40

-- How far over the ground a line lies, and a name floats, in metres.
local OVER, NAMED = 0.12, 3.2

-- How much of a view's width one letter of a name takes on a page, and how
-- much of it a name on its plate takes from top to bottom.
local LETTER, ROW = 0.017, 0.042

-- How much a live view sees of what is a metre off, from its middle to its
-- top: its camera sees 50 degrees, and has what it shows in with `SPARE`
-- room round it. A stage is about 16 wide to 9 high.
local UP, SPARE = math.tan(math.rad(25)), 1.1
local ALONG = UP * 16 / 9

-- How far below its middle a view's own buttons begin, as a share of its
-- width: they stand over the middle of its foot.
local BUTTONS = 9 / 32 - 0.09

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
		table.insert(out, { at[1] + right * c + back * s, at[2], at[3] - right * s + back * c })
	end
	return out
end

-- A crowd's place as { points, closed }, or nil where it is everywhere.
function view.outline(crowd)
	if crowd.place == "route" then
		return { points = crowd.points, closed = crowd.round }
	elseif crowd.size == nil then
		return nil
	end
	return { points = corners(crowd.at, crowd.size[1], crowd.size[3], crowd.turn, crowd.place == "stand"), closed = true }
end

local function over(point, up)
	return { point[1], point[2] + up, point[3] }
end

-- A list of drawings that stops at the most a view takes.
local function sheet()
	local drawings, lines = {}, 0
	local on = {}
	function on.line(from, to, colour, kind)
		if lines < LINES then
			lines += 1
			table.insert(drawings, { kind = kind or "line", from = over(from, OVER), to = over(to, OVER), colour = colour })
		end
	end
	-- A line through every point, with an arrow that says which way.
	function on.path(points, closed, colour, arrow)
		local last = if closed then #points else #points - 1
		for i = 1, last do
			on.line(points[i], points[i % #points + 1], colour, if arrow and i == last then "arrow" else nil)
		end
	end
	function on.add(drawing)
		table.insert(drawings, drawing)
	end
	on.drawings = drawings
	return on
end

local function outlined(on, crowd, colour)
	local place = view.outline(crowd)
	if place and #place.points > 1 then
		on.path(place.points, place.closed, colour, crowd.place == "route")
	end
	return place
end

-- The box round some points, `room` metres wider on every side.
local function round(points, room)
	local low, high = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, point in ipairs(points) do
		for k = 1, 3 do
			low[k], high[k] = math.min(low[k], point[k]), math.max(high[k], point[k])
		end
	end
	for _, k in ipairs({ 1, 3 }) do
		low[k] -= room
		high[k] += room
	end
	return low, high
end

local function halfway(a, b)
	return { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
end

-- The middle of each stretch of a line, the nearest to `from` first.
local function middles(lines, from)
	local out = {}
	for _, line in ipairs(lines) do
		for i = 2, #line.points do
			table.insert(out, halfway(line.points[i - 1], line.points[i]))
		end
	end
	table.sort(out, function(a, b)
		return (a[1] - from[1]) ^ 2 + (a[3] - from[3]) ^ 2 < (b[1] - from[1]) ^ 2 + (b[3] - from[3]) ^ 2
	end)
	return out
end

-- What the view's camera sees of `look`, going far enough back to have every
-- corner of its box in. Answers how many metres wide the picture is where a
-- point lies, more the further back it is, and where in the picture the
-- point is, right of its middle and below it, in shares of that width.
local function seen_by(look)
	local middle, tilt = halfway(look.min, look.max), math.rad(-look.pitch)
	local s, c = math.sin(tilt), math.cos(tilt)
	local wide, high, deep = look.max[1] - middle[1], look.max[2] - middle[2], look.max[3] - middle[3]
	local off = 0
	for _, y in ipairs({ -high, high }) do
		for _, z in ipairs({ -deep, deep }) do
			local share = math.max(wide / ALONG, math.abs(y * c - z * s) / UP)
			off = math.max(off, share * SPARE + y * s + z * c)
		end
	end
	local function across(at)
		return 2 * ALONG * (off - (at[3] - middle[3]) * c - (at[2] - middle[2]) * s)
	end
	return across, function(at)
		return (at[1] - middle[1]) / across(at), ((at[3] - middle[3]) * s - (at[2] - middle[2]) * c) / across(at)
	end
end

-- Where each name goes: the first of its `spots` where it covers no other.
-- One with nowhere to go is left out. Answers the names to draw and how
-- many were left out.
local function placed(names, look)
	local put, left_out = {}, 0
	local _, spot_of = seen_by(look)
	local function free(at, text)
		local x, y = spot_of(at)
		for _, other in ipairs(put) do
			local ox, oy = spot_of(other.at)
			local apart = (#text + #other.text + 4) / 2 * LETTER
			if math.abs(x - ox) < apart and math.abs(y - oy) < ROW then
				return false
			end
		end
		return true
	end
	for _, name in ipairs(names) do
		local at
		for _, spot in ipairs(name.spots) do
			if free(spot, name.text) then
				at = spot
				break
			end
		end
		if at and #put < LABELS then
			table.insert(put, { at = at, text = name.text, colour = name.colour })
		else
			left_out += 1
		end
	end
	return put, left_out
end

-- Writes every name where it has room, and answers how many had none. When
-- some have none and they have a `brief` text, they are all written so.
local function name_all(on, names, look)
	local put, left_out = placed(names, look)
	if left_out > 0 and names[1].brief then
		for _, name in ipairs(names) do
			name.text = name.brief
		end
		put, left_out = placed(names, look)
	end
	for _, name in ipairs(put) do
		on.add({ kind = "label", at = over(name.at, NAMED), text = name.text, colour = name.colour })
	end
	return left_out
end

-- Where a crowd's name may go, the best first: the middle of its place or
-- one of its sides, along its route, or on one of its streets.
local function name_spots(crowd, place, roads, middle)
	if place == nil then
		local spots = middles(roads, middle)
		return if #spots > 0 then spots else { crowd.at }
	elseif #place.points == 0 then
		return { crowd.at }
	end
	local centre = paths.box(place.points)
	if crowd.place == "route" then
		local spots = middles({ place }, centre)
		return if #spots > 0 then spots else { centre }
	end
	local spots = { centre }
	for i, point in ipairs(place.points) do
		table.insert(spots, halfway(point, place.points[i % #place.points + 1]))
	end
	return spots
end

-- Looks down on some points, `room` metres wider on every side, and further
-- in front of them where the view's own buttons would stand over the nearest
-- of them, or over a name `rows` rows below it.
local function above(points, room, pitch, rows)
	local low, high = round(points, room)
	local s, c = math.sin(math.rad(-pitch)), math.cos(math.rad(-pitch))
	-- How far in front of the box's middle the buttons begin, as a share of
	-- how far its front is, in a picture just high enough to have it in.
	local lowest = 2 * ALONG * (BUTTONS - rows * ROW)
	local clear = lowest * (SPARE * s / UP + c) / (s + lowest * c)
	high[3] += math.max(0, ((high[3] - low[3]) * (1 - clear) - 2 * room) / (1 + clear))
	return { min = low, max = high, yaw = 0, pitch = pitch }
end

-- The points of a crowd's place, or of every road for one that is on all
-- of them.
local function ground_of(crowd, place, roads)
	local points = {}
	if place then
		points = place.points
	else
		for _, road in ipairs(roads) do
			for _, point in ipairs(road.points) do
				table.insert(points, point)
			end
		end
	end
	return if #points > 0 then points else { crowd.at }
end

-- Every crowd from above, or the one called `chosen` from nearer, as
-- { look, drawings, unnamed }, where `unnamed` is how many names had no
-- room. `roads` are the streets of a crowd that is on every one. A `flat`
-- picture is the ground itself, seen from straight above.
function view.town(crowds, stops, roads, chosen, flat)
	local on, seen, names = sheet(), {}, {}
	local order = table.clone(crowds)
	-- The chosen one first, then the biggest, so it is never them a big
	-- town leaves out.
	table.sort(order, function(a, b)
		if (a.id == chosen) ~= (b.id == chosen) then
			return a.id == chosen
		elseif a.people ~= b.people then
			return a.people > b.people
		end
		return a.id < b.id
	end)
	local picked, streets
	for _, crowd in ipairs(order) do
		local colour = COLOURS[crowd.place]
		if crowd.id == chosen then
			colour = CHOSEN
		elseif chosen then
			colour ..= QUIET
		end
		local place = outlined(on, crowd, colour)
		local points = ground_of(crowd, place, roads)
		if place == nil then
			streets = streets or colour
		end
		if crowd.id == chosen then
			picked = points
		end
		for _, point in ipairs(points) do
			table.insert(seen, point)
		end
		table.insert(names, {
			text = string.format("%s: %s", short(crowd.name, 25), say.count(crowd.people)),
			colour = colour,
			crowd = crowd,
			place = place,
		})
	end
	for i, stop in ipairs(stops) do
		if i <= STOPS then
			table.insert(seen, stop.at)
			on.add({ kind = "ring", at = over(stop.at, OVER), radius = 1.2, colour = STOP })
		end
	end
	-- After every outline, since a big town has more streets than lines.
	if streets then
		for _, road in ipairs(roads) do
			on.path(road.points, road.round, streets)
		end
	end
	local look = if picked then above(picked, 3, if flat then -90 else -50, 0.5) else above(seen, 6, if flat then -90 else -62, 0.5)
	local middle = halfway(look.min, look.max)
	for _, name in ipairs(names) do
		name.spots = name_spots(name.crowd, name.place, roads, middle)
	end
	local unnamed = name_all(on, names, look)
	return { look = look, drawings = on.drawings, unnamed = unnamed }
end

-- Down on the ground `far` metres round `at`, near enough to draw on, or
-- on every street for people who go along all of them.
function view.ground(at, roads, far, flat)
	local points = {}
	for _, road in ipairs(roads or {}) do
		for _, point in ipairs(road.points) do
			table.insert(points, point)
		end
	end
	if #points > 0 then
		return { look = above(points, 6, if flat then -90 else -62, 0) }
	end
	return { look = { at = over(at, 1), radius = far, yaw = 0, pitch = -55 } }
end

-- Down on one crowd's place, outlined, to paint it.
function view.over(crowd, roads, flat)
	local on = sheet()
	local place = outlined(on, crowd, COLOURS[crowd.place])
	return { look = above(ground_of(crowd, place, roads), 3, if flat then -90 else -55, 0), drawings = on.drawings }
end

-- One crowd from nearby, where it is thickest: the middle of its place,
-- its busiest-looking bend or the street nearest the middle of the roads.
-- A stand is seen from in front. `far` metres of it fit in the picture.
function view.crowd(crowd, roads, far)
	local on = sheet()
	local place = outlined(on, crowd, COLOURS[crowd.place])
	local at, turn = crowd.at, 0
	if crowd.place == "route" and #crowd.points > 1 then
		local half = math.ceil(#crowd.points / 2)
		at = halfway(crowd.points[half], crowd.points[half % #crowd.points + 1])
	elseif crowd.place == "stand" then
		at, turn = paths.box(place.points), crowd.turn + 180
	elseif place == nil then
		at = middles(roads, paths.box(ground_of(crowd, nil, roads)))[1] or at
	end
	if place and crowd.place ~= "route" then
		far = math.min(far, math.max(6, math.sqrt(crowd.size[1] ^ 2 + crowd.size[3] ^ 2) / 2))
	end
	return { look = { at = over(at, 1), radius = far, yaw = turn, pitch = -24 }, drawings = on.drawings, middle = at }
end

-- What `seen` shows, with a ring as far as `reach` round `at`, counted in
-- `unit`, and the view far enough back to have most of it in.
function view.reach(seen, at, reach, unit)
	table.insert(seen.drawings, { kind = "ring", at = over(at, OVER), radius = reach, colour = STOP })
	table.insert(seen.drawings, {
		kind = "label",
		at = over(at, NAMED),
		text = string.format("Reaches %g %s", reach, unit),
		colour = STOP,
	})
	seen.look.radius = math.clamp(reach * 0.8, seen.look.radius, 60)
	return seen
end

-- The places of a town, each ringed, with its name and its part in
-- people's lives where there is room to read it. `places` holds { name, at }
-- by role, and a place with two roles is named once with both.
function view.homes(places)
	local on, seen, names, by_place = sheet(), {}, {}, {}
	for _, part in ipairs(PARTS) do
		for i, place in ipairs(places[part.id]) do
			table.insert(seen, place.at)
			local key = string.format("%s %.1f %.1f", place.name, place.at[1], place.at[3])
			local before = by_place[key]
			if before then
				before.text ..= " and " .. part.word
			elseif i <= LABELS then
				on.add({ kind = "ring", at = over(place.at, OVER), radius = 2.5, colour = part.colour })
				local name = {
					text = string.format("%s, %s", short(place.name, 23), part.word),
					-- Its ring's colour says its part too.
					brief = short(place.name, 23),
					colour = part.colour,
					at = place.at,
				}
				by_place[key] = name
				table.insert(names, name)
			end
		end
	end
	if #seen == 0 then
		return nil
	end
	local look = above(seen, 10, -48, 1.4)
	-- Just behind its ring or in front of it, which leaves the ring in sight,
	-- or over it where there is no room for either.
	local across, lean = seen_by(look), math.sin(math.rad(-look.pitch))
	for _, name in ipairs(names) do
		local x, y, z = name.at[1], name.at[2], name.at[3]
		local row = 0.7 * ROW * across(name.at) / lean
		name.spots = { { x, y, z - row }, { x, y, z + row }, name.at }
	end
	return { look = look, drawings = on.drawings, unnamed = name_all(on, names, look) }
end

-- Where cars come and go round the player at `at`.
function view.traffic(at, near, far)
	return {
		look = { at = at, radius = near * 1.25, yaw = 0, pitch = -58 },
		drawings = {
			{ kind = "ring", at = over(at, OVER), radius = near, colour = "#ffb03d" },
			{ kind = "ring", at = over(at, OVER), radius = far, colour = "#ff6b5e" },
			{ kind = "label", at = { at[1], at[2] + NAMED, at[3] - near }, text = "Cars appear past this line", colour = "#ffb03d" },
			{ kind = "label", at = over(at, NAMED), text = "The player", colour = "#ffffff" },
		},
	}
end

return view
