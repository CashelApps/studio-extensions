-- Holes, flooding and sinking, for any game with boats: how fast water
-- comes in through a hole or over the side, how it spreads from hold to
-- hold, what the pumps and buckets take out, and how the weight of it
-- lists and trims the boat.
--
-- Plain rules and numbers in metres, seconds and kilograms, touching no
-- game: the caller says where the sea stands outside each hole, and gets
-- back the water in each hold and the turning force it makes.
--
-- A boat's own space is hulls.luau's: x to starboard, y up from the middle
-- of the hull, z astern. Holds count from the bow, 1 to 6.

local Damage = {}

local WATER = 1000
local GRAVITY = 9.81
-- How much of a hole the water really streams through.
local STREAM = 0.6

Damage.MOST_HOLDS = 6

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

export type Ship = {
	length: number,
	beam: number,
	depth: number,
	holds: number,
	each: number, -- kilograms of water a hold takes, full
	walls: number, -- how high the walls between holds stand, 0 to 1
	open: number, -- how freely a sea over the rail pours in, 0 to 1
	pump: number, -- kilograms a second
}

export type Hold = {
	water: number, -- kilograms aboard in this hold
	hole: number, -- square metres open to the sea
	high: number, -- the hole's height over the middle of the hull
	side: number, -- -1 port, 1 starboard, 0 the bottom
}

-- How freely the sea pours in over the rail, by what is on the deck: an
-- open boat fills, a decked one lets a little down its hatches.
Damage.OPEN = { open = 1, cuddy = 0.6, cabin = 0.12, wheelhouse = 0.06, bridge = 0.04, castle = 0.08, sealed = 0 }

-- A design (hulls.luau) as the flooding rules want it; `volume` is what
-- its hull holds, cubic metres.
function Damage.ship(d: any, volume: number): Ship
	return {
		length = d.length,
		beam = d.beam,
		depth = d.depth,
		holds = d.holds,
		-- Logs drink a little; nothing else stops them floating.
		each = volume * WATER / d.holds * (if d.shape == "raft" then 0.12 else 1),
		walls = d.walls / 100,
		open = Damage.OPEN[d.top] or 0.1,
		pump = d.pump,
	}
end

function Damage.dry(ship: Ship): { Hold }
	local holds = {}
	for i = 1, ship.holds do
		holds[i] = { water = 0, hole = 0, high = 0, side = 0 }
	end
	return holds
end

-- Where a hold's middle is along the hull (z: negative towards the bow).
function Damage.along(ship: Ship, hold: number): number
	return ((hold - 0.5) / ship.holds - 0.5) * ship.length * 0.9
end

-- The hold a place along the hull is in.
function Damage.hold_at(ship: Ship, z: number): number
	return clamp(math.floor((z / (ship.length * 0.9) + 0.5) * ship.holds) + 1, 1, ship.holds)
end

-- The height of the water inside a hold, over the middle of the hull.
function Damage.level(ship: Ship, hold: Hold): number
	return -ship.depth / 2 + ship.depth * clamp(hold.water / ship.each, 0, 1)
end

-- The hole a blow makes, square metres: none under what the planks take
-- (`tough`, metres a second), then more with the square of the speed over
-- that. A boat's own size sets the scale, so a dinghy's hole is small and
-- a ship's is big, and `weight` above 1 is a heavier thing hitting it.
function Damage.hole_of(ship: Ship, speed: number, tough: number, weight: number?): number
	if speed <= tough or tough <= 0 then
		return 0
	end
	local over = (speed / tough) ^ 2 - 1
	local most = ship.depth * ship.length / ship.holds * 0.06
	return math.min(0.0035 * ship.length * ship.depth ^ 0.5 * over * (weight or 1) * 0.35, most)
end

-- Opens a hole, or makes one bigger. A second hole in the same hold keeps
-- the lower place, which is the one that lets more in.
function Damage.breach(holds: { Hold }, index: number, area: number, high: number, side: number)
	local hold = holds[index]
	if not hold or area <= 0 then
		return
	end
	if hold.hole <= 0 or high < hold.high then
		hold.high = high
		hold.side = side
	end
	hold.hole += area
end

-- Closes up to `area` of the holes in a hold, and answers what is left.
function Damage.patch(holds: { Hold }, index: number, area: number): number
	local hold = holds[index]
	if not hold then
		return 0
	end
	hold.hole = math.max(hold.hole - area, 0)
	if hold.hole < 1e-5 then
		hold.hole = 0
	end
	return hold.hole
end

-- How fast water streams through a hole with the sea `outside` and the
-- water inside at `inside` (heights in the boat's own terms), kilograms a
-- second: in when positive, back out when the hold stands higher.
function Damage.stream(area: number, high: number, outside: number, inside: number): number
	if area <= 0 then
		return 0
	end
	local over_out = outside - high
	local over_in = inside - high
	if over_out <= 0 and over_in <= 0 then
		return 0
	end
	local head = math.max(over_out, 0) - math.max(over_in, 0)
	local rate = STREAM * area * math.sqrt(2 * GRAVITY * math.abs(head)) * WATER
	return if head >= 0 then rate else -rate
end

-- How fast a sea `over` metres above a rail `long` metres long pours in.
function Damage.swamping(ship: Ship, over: number, long: number): number
	if over <= 0 or ship.open <= 0 then
		return 0
	end
	return ship.open * 1.7 * long * math.min(over, ship.depth) ^ 1.5 * WATER * 0.35
end

export type Flow = {
	entering: number, -- kilograms a second, holes and rail together
	pumped: number,
	total: number,
	full: number, -- 0 dry to 1 full, the whole hull
	worst: number, -- the hold taking most, 0 for none
}

-- One step of `dt` seconds. `outside(i)` is how high the sea stands at
-- hold i's hole, over the middle of the hull and square to its deck;
-- `rail` how far the sea is over the lower rail, and `bail` what the crew
-- throw out by hand, kilograms a second.
function Damage.step(ship: Ship, holds: { Hold }, outside: (number) -> number, rail: number, bail: number, dt: number): Flow
	local entering = 0
	local worst, most = 0, 0
	local over = Damage.swamping(ship, rail, ship.length * 0.8) / ship.holds
	for i, hold in holds do
		local inside = Damage.level(ship, hold)
		local sea = outside(i)
		local rate = Damage.stream(hold.hole, hold.high, sea, inside)
		-- Never past level with the sea in one step.
		if rate ~= 0 then
			local gap = math.abs(math.max(sea, hold.high) - math.max(inside, hold.high)) / ship.depth * ship.each
			local moved = math.min(math.abs(rate) * dt, gap * 0.5)
			rate = (if rate > 0 then moved else -moved) / dt
		end
		rate += over
		local before = hold.water
		hold.water = clamp(hold.water + rate * dt, 0, ship.each)
		local came = (hold.water - before) / dt
		entering += came
		if came > most then
			worst, most = i, came
		end
	end
	-- Over the walls into the next hold, both ways, the higher into the
	-- lower down to the top of the wall.
	local wall = ship.each * ship.walls
	for i = 1, ship.holds - 1 do
		local a, b = holds[i], holds[i + 1]
		local high, low = if a.water >= b.water then a else b, if a.water >= b.water then b else a
		local spill = high.water - math.max(low.water, wall)
		if spill > 0 then
			-- Level again in about two seconds.
			local moved = spill * 0.5 * (1 - math.exp(-dt * 1.5))
			high.water -= moved
			low.water += moved
		end
	end
	-- The pumps and buckets draw on the fullest hold first.
	local take = (ship.pump + math.max(bail, 0)) * dt
	local pumped = 0
	for _ = 1, ship.holds do
		if take <= 0 then
			break
		end
		local fullest: Hold? = nil
		for _, hold in holds do
			if hold.water > 0 and (not fullest or hold.water > fullest.water) then
				fullest = hold
			end
		end
		if not fullest then
			break
		end
		local out = math.min(take, fullest.water)
		fullest.water -= out
		take -= out
		pumped += out
	end
	local total = 0
	for _, hold in holds do
		total += hold.water
	end
	return { entering = entering, pumped = pumped / dt, total = total, full = total / (ship.each * ship.holds), worst = worst }
end

-- The turning force the water aboard makes about the boat's middle, newton
-- metres: `list` leans it to starboard and `trim` puts its bow down. Loose
-- water runs to the low side, and a hold part full slops most; water also
-- gathers on the holed side first. `heel` is the lean now, starboard down,
-- and `pitch` how far its bow is down, degrees.
function Damage.moments(ship: Ship, holds: { Hold }, heel: number, pitch: number): (number, number)
	local list, trim = 0, 0
	local long = ship.length * 0.9 / ship.holds
	local lean = math.tan(math.rad(clamp(heel, -60, 60)))
	local nose = math.tan(math.rad(clamp(pitch, -45, 45)))
	for i, hold in holds do
		if hold.water > 0 then
			local full = clamp(hold.water / ship.each, 0, 1)
			local deep = math.max(full * ship.depth, 0.02)
			local weight = hold.water * GRAVITY
			-- A wide shallow puddle shifts far; a full hold can't shift.
			local slack = 1 - full * full
			local wide = ship.beam * 0.8
			local side = clamp(wide * wide / (12 * deep) * lean, -wide / 2, wide / 2) * slack
			side = clamp(side + hold.side * wide * 0.2 * slack, -wide / 2, wide / 2)
			local fore = clamp(long * long / (12 * deep) * nose, -long / 2, long / 2) * slack
			list += weight * side
			trim += weight * (fore - Damage.along(ship, i))
		end
	end
	return list, trim
end

export type Forecast = {
	sinks: boolean,
	seconds: number, -- until it goes under, or settles
	water: number, -- aboard at the end
	side: number, -- how much side shows at the end
	line: { { seconds: number, water: number } },
}

-- What becomes of a boat with these holes, still water, nobody bailing:
-- when it sinks, or how low it settles. `middle_at(water)` is how high the
-- sea stands over the middle of the hull with that much aboard, nil once
-- it is too heavy to float.
function Damage.forecast(ship: Ship, holds: { Hold }, middle_at: (number) -> number?, seconds: number): Forecast
	local dt = math.max(seconds / 600, 0.25)
	local line = {}
	local t, water = 0, 0
	local still = 0
	local middle = middle_at(0)
	while t < seconds do
		if not middle then
			break
		end
		local sea = middle
		local flow = Damage.step(ship, holds, function(_: number): number
			return sea
		end, sea - ship.depth / 2, 0, dt)
		if #line == 0 or t - line[#line].seconds >= seconds / 40 then
			table.insert(line, { seconds = t, water = flow.total })
		end
		still = if math.abs(flow.total - water) < ship.each * ship.holds * 1e-5 * dt then still + dt else 0
		water = flow.total
		t += dt
		middle = middle_at(water)
		if still > 20 then
			break
		end
	end
	table.insert(line, { seconds = t, water = water })
	return { sinks = middle == nil, seconds = t, water = water, side = if middle then ship.depth / 2 - middle else 0, line = line }
end

-- The holds as a short line of text, and back, for a game to keep: four
-- numbers a hold, in kilograms, square centimetres, centimetres and side.
-- Kilograms keep two places, so a slow leak still adds up.
function Damage.write(holds: { Hold }): string
	local parts = {}
	for i, hold in holds do
		parts[i] = string.format("%.10g %.10g %d %d", math.floor(hold.water * 100 + 0.5) / 100, math.floor(hold.hole * 100000 + 0.5) / 10, math.floor(hold.high * 100 + 0.5), hold.side)
	end
	return table.concat(parts, ",")
end

function Damage.read(ship: Ship, text: string): { Hold }
	local holds = Damage.dry(ship)
	local i = 0
	for part in string.gmatch(text, "[^,]+") do
		i += 1
		local water, hole, high, side = string.match(part, "^([%d%.]+) ([%d%.]+) (%-?%d+) (%-?%d+)$")
		if holds[i] and water then
			holds[i] = { water = tonumber(water) :: number, hole = (tonumber(hole) :: number) / 10000, high = (tonumber(high) :: number) / 100, side = tonumber(side) :: number }
		end
	end
	return holds
end

return Damage
