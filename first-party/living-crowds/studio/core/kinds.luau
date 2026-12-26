-- The ready-made places a crowd fills. Each says where its people go (the
-- streets, an open area, a route or a stand), how thick they are and how
-- they behave. Plain data in metres, seconds and shares, with nothing of
-- any one engine in it.

local kinds = {}

-- People a square metre where a place is as full as usual, after John
-- Fruin's levels of service for people on foot: under 0.1 everybody walks
-- as they like, at 0.5 they weave past one another, and over 2 they stand
-- shoulder to shoulder.
kinds.FULLEST = 2.5

-- How full a place is asked to be: for an open place, times its usual
-- density; for a stand, the share of its seats taken.
kinds.FULL = {
	{ id = "quiet", label = "Quiet", times = 0.35, seats = 0.3 },
	{ id = "usual", label = "Usual", times = 1, seats = 0.75 },
	{ id = "busy", label = "Busy", times = 2, seats = 0.92 },
	{ id = "packed", label = "Full", times = 4, seats = 1 },
}

-- How deep people stand in a picture seen from the side, where whoever is
-- further off is behind the others.
kinds.DEEP = 3

-- Each kind's `size` is over the ground; `side` is how wide and how high it
-- is in a picture seen from the side.
kinds.LIST = {
	{
		id = "street",
		label = "Busy street",
		about = "People walk the pavements both ways and cross when the lights let them.",
		place = "streets",
		people = 400,
		pace = 1.4,
		together = 0.3,
		day = "town",
		noise = "look",
	},
	{
		id = "market",
		label = "Market",
		about = "Shoppers wander between stalls, stop to buy and stand about talking.",
		place = "area",
		size = { 40, 0, 40 },
		side = { 40, 3 },
		density = 0.3,
		pace = 0.9,
		together = 0.4,
		standing = 0.4,
		act = "talk",
		day = "market",
		noise = "flee",
	},
	{
		id = "square",
		label = "Town square",
		about = "People cross an open square, meet and stand in small groups.",
		place = "area",
		size = { 50, 0, 50 },
		side = { 50, 3 },
		density = 0.1,
		pace = 1.2,
		together = 0.35,
		standing = 0.35,
		act = "talk",
		day = "town",
		noise = "look",
	},
	{
		id = "stadium",
		label = "Stadium stand",
		about = "Rows of seated fans on a rising bank, all facing the pitch.",
		place = "stand",
		size = { 40, 10, 18 },
		side = { 40, 8 },
		seat = 0.6,
		row = 0.9,
		loose = 0,
		pace = 1.4,
		together = 0.2,
		act = "sit",
		day = "always",
		noise = "none",
	},
	{
		id = "concert",
		label = "Concert crowd",
		about = "A tight audience on its feet in front of a stage.",
		place = "stand",
		size = { 24, 0, 16 },
		side = { 24, 5 },
		seat = 0.65,
		row = 0.75,
		loose = 1,
		pace = 1.4,
		together = 0.2,
		act = "dance",
		day = "evening",
		noise = "none",
	},
	{
		id = "rally",
		label = "Rally",
		about = "A loose crowd that cheers together and scatters if something goes bang.",
		place = "stand",
		size = { 30, 0, 24 },
		side = { 30, 5 },
		seat = 0.9,
		row = 1,
		loose = 0.8,
		pace = 1.4,
		together = 0.2,
		act = "cheer",
		day = "always",
		noise = "flee",
	},
	{
		id = "queue",
		label = "Queue",
		about = "One long line waiting for a door, a ride or a counter.",
		place = "stand",
		size = { 0.8, 0, 14 },
		side = { 12, 1 },
		seat = 0.7,
		row = 0.75,
		loose = 0.25,
		pace = 1.2,
		together = 0.2,
		act = "wait",
		day = "shops",
		noise = "look",
	},
	{
		id = "stroll",
		label = "Promenade",
		about = "People stroll both ways along a path you draw.",
		place = "route",
		width = 4,
		density = 0.08,
		pace = 1,
		together = 0.5,
		day = "town",
		noise = "look",
	},
	{
		id = "parade",
		label = "Parade",
		about = "Everyone goes the same way round a route you draw, side by side.",
		place = "route",
		width = 6,
		density = 0.45,
		round = true,
		pace = 0.9,
		together = 0.8,
		day = "always",
		noise = "look",
	},
	{
		id = "race",
		label = "Runners",
		about = "A field of runners goes round a course.",
		place = "route",
		width = 5,
		density = 0.12,
		round = true,
		pace = 3.4,
		together = 0.1,
		day = "always",
		noise = "none",
	},
	{
		id = "park",
		label = "Park or beach",
		about = "A few people spread far apart, mostly staying where they are.",
		place = "area",
		size = { 80, 0, 60 },
		side = { 80, 3 },
		density = 0.02,
		pace = 1,
		together = 0.5,
		standing = 0.7,
		act = "sit",
		day = "daylight",
		noise = "look",
	},
	{
		id = "station",
		label = "Station hall",
		about = "Commuters hurry through, thickest at the start and end of the day.",
		place = "area",
		size = { 50, 0, 24 },
		side = { 50, 3 },
		density = 0.2,
		pace = 1.7,
		together = 0.1,
		standing = 0.15,
		act = "look",
		day = "commute",
		noise = "flee",
	},
}

local by_id = {}
for _, kind in ipairs(kinds.LIST) do
	by_id[kind.id] = kind
end

function kinds.of(id)
	return by_id[id]
end

function kinds.names()
	local names = {}
	for _, kind in ipairs(kinds.LIST) do
		table.insert(names, kind.id)
	end
	return names
end

-- How full `id` asks a place to be, or as full as usual.
function kinds.full(id)
	for _, full in ipairs(kinds.FULL) do
		if full.id == id then
			return full
		end
	end
	return kinds.FULL[2]
end

-- How many seats, or standing places, a stand has.
function kinds.seats(size, seat, row)
	local across = math.max(1, math.floor(size[1] / seat + 1e-6))
	local rows = math.max(1, math.floor(size[3] / row + 1e-6))
	return across * rows
end

-- How big the place of `kind` usually is, for people `unit` times as tall
-- as real ones, seen from the side or not.
function kinds.size(kind, unit, side)
	if kind.size == nil then
		return nil
	end
	local size = if side then { kind.side[1], 0, kind.side[2] } else kind.size
	return { size[1] * unit, size[2] * unit, size[3] * unit }
end

-- The ground of an open place or a route, in square metres, or nil for
-- streets. In a picture seen from the side people are only `deep` metres
-- deep, however high the place is.
local function ground(place, size, length, width, deep)
	deep = deep or math.huge
	if place == "route" then
		return length * math.min(width, deep)
	elseif place == "area" then
		return size[1] * (if deep < math.huge then deep else size[3])
	end
	return nil
end

-- How many people an open place or a route has room for, or nil for
-- streets. It takes what `kinds.people` does.
function kinds.room(place, size, length, width, deep, unit)
	unit = unit or 1
	local room = ground(place, size, length, width, deep and deep * unit)
	return room and math.floor(room * kinds.FULLEST / (unit * unit) + 0.5)
end

-- How many people make `kind` as full as `full` says, over `size` metres
-- (across, up, back) or a route `length` metres long and `width` wide. In a
-- picture seen from the side they are only `deep` metres deep, and people
-- `unit` times as tall as real ones take more room.
function kinds.people(kind, full, size, length, width, deep, unit)
	local asked = kinds.full(full)
	if kind.place == "stand" then
		local seats = kinds.seats(size, kind.seat, kind.row)
		return math.max(1, math.floor(seats * asked.seats + 0.5))
	end
	if kind.place == "streets" then
		return math.floor(kind.people * asked.times + 0.5)
	end
	unit = unit or 1
	local density = math.min(kinds.FULLEST, kind.density * asked.times) / (unit * unit)
	local room = ground(kind.place, size, length, width, deep and deep * unit)
	return math.clamp(math.floor(room * density + 0.5), 1, 20000)
end

return kinds
