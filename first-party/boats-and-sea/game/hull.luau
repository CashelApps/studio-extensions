-- The hull behaviour: holes, holds and sinking for any boat, one the
-- Dockyard built or the game's own. A knock or a shot opens a hole, the
-- sea comes in through it and over the rail, the pumps and the crew fight
-- it, and the water aboard weighs the boat down and leans it over. The
-- rules are damage.luau's; this reads where the boat and the sea are and
-- gives back the weight and the lean.

local Damage = require(game.ReplicatedStorage["cashel-boats_and_sea-damage"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local KIND = Aboard.HULL
local turned, unturned = Aboard.turned, Aboard.unturned
-- Its holds fill in steps this many ticks apart, each boat on its own turn.
local FLOOD_EVERY = 4
-- Where a hole is, kept as one number: its height in the hull, and this much
-- more on the starboard side, or less on the port.
local SIDE = 1000

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

-- Where the holes of a pair of holds are kept.
local SPOTS = { "boats_hull.spots12", "boats_hull.spots34", "boats_hull.spots56" }

local function write(self, holds)
	local function spot(hold)
		return if hold and hold.hole > 0 then hold.side * SIDE + hold.high else 0
	end
	for i, hold in holds do
		put(self, "boats_hull.hold" .. i, hold.water, hold.hole * 10000)
		if i % 2 == 1 then
			put(self, SPOTS[(i + 1) // 2], spot(hold), spot(holds[i + 1]))
		end
	end
end

-- What the rules need to know of her every tick, from her own state: worked
-- out from her design as she comes into play, when she takes the damage she
-- starts with too, and only read after.
local function figures(self)
	local length, beam = game.get(self, "boats_hull.size")
	local depth, mass = game.get(self, "boats_hull.deep")
	local holds, each = game.get(self, "boats_hull.holds")
	local new = length == 0
	if new then
		local k = Aboard.known(Aboard.design(self, script.Parent))
		length, beam, depth, mass, holds, each = k.length, k.beam, k.depth, k.mass, k.holds, k.each
		put(self, "boats_hull.size", length, beam)
		put(self, "boats_hull.deep", depth, mass)
		put(self, "boats_hull.holds", holds, each)
	end
	local ship = { length = length, beam = beam, depth = depth, holds = holds, each = each }
	if new then
		local starts = game.setting(self, "starts", KIND)
		if starts ~= "" and game.setting(self, "flooding", KIND) then
			local hurt = Damage.hurt(ship, starts)
			local water = 0
			for _, hold in hurt do
				water += hold.water
			end
			write(self, hurt)
			put(self, "boats_hull.water", water / (each * holds))
		end
	end
	return { length = length, beam = beam, depth = depth, mass = mass, ship = ship }
end

-- And what they need only while there is water about, from her design.
local function in_trouble(self, k)
	local all = Aboard.known(Aboard.design(self))
	k.volume, k.spare = all.volume, all.spare
	k.ship.walls, k.ship.open, k.ship.pump = all.walls, all.open, all.pump
end

local function read(self, k)
	local holds = Damage.dry(k.ship)
	for i, hold in holds do
		local water, hole = game.get(self, "boats_hull.hold" .. i)
		hold.water, hold.hole = water, hole / 10000
		if hole > 0 then
			local spot = select((i - 1) % 2 + 1, game.get(self, SPOTS[(i + 1) // 2]))
			hold.side = math.floor(spot / SIDE + 0.5)
			hold.high = spot - hold.side * SIDE
		end
	end
	return holds
end

-- How she is, by its place in Damage.STATES, and the event that tells it.
local function state(self, now, was)
	if now == was then
		return
	end
	put(self, "boats_hull.state", now)
	local capsized = Damage.CAPSIZED
	if was == capsized and now ~= capsized then
		game.emit("boats_righted", self)
	end
	if now ~= 0 then
		game.emit("boats_" .. Damage.STATES[now + 1], self)
	end
end

-- Opens a hole where the world point is, `area` square metres, and tells
-- the game which hold took it.
local function hole(self, k, x, y, z, area)
	if area <= 0 then
		return
	end
	local px, py, pz = game.position_xyz(self)
	local qx, qy, qz, qw = game.rotation(self)
	local lx, ly, lz = unturned(x - px, y - py, z - pz, qx, qy, qz, qw)
	local holds = read(self, k)
	local index = Damage.hold_at(k.ship, lz)
	local side = if math.abs(lx) < k.beam * 0.2 then 0 elseif lx > 0 then 1 else -1
	Damage.breach(holds, index, area, clamp(ly, -k.depth / 2, k.depth / 2), side)
	write(self, holds)
	game.emit_with("boats_hit", { hold = index, side = side, square_centimetres = math.floor(area * 10000 + 0.5) }, self)
end

-- The people aboard who are working: `boats_crew` on a character says
-- which boat it is on and whether it has its hands full.
local function hands(self)
	local n = 0
	local known, crew = pcall(game.objects, "boats_crew")
	for _, one in if known then crew else {} do
		if Aboard.get(one, "boats_crew.boat") == self and Aboard.get(one, "boats_crew.working") then
			n += 1
		end
	end
	return n
end

-- One turn at the holds: what comes in, what goes out, how she is.
local function flood(self, k, holds, dt, px, py, pz, qx, qy, qz, qw, up)
	local was = game.get(self, "boats_hull.state")
	local trouble = false
	for _, hold in holds do
		trouble = trouble or hold.water > 0 or hold.hole > 0
	end
	-- How far the sea stands over a place on the boat.
	local function over(x, y, z)
		local wx, wy, wz = turned(x, y, z, qx, qy, qz, qw)
		local top = game.water_at(px + wx, py + wy, pz + wz)
		return if top then top - (py + wy) else -math.huge
	end
	local rail = math.max(over(-k.beam * 0.47, k.depth / 2, 0), over(k.beam * 0.47, k.depth / 2, 0))
	if rail < 0 and not trouble then
		state(self, if up < 0.1 then Damage.CAPSIZED else 0, was)
		return
	end
	in_trouble(self, k)
	local lean = math.max(math.abs(up), 0.2)
	local work = game.setting(self, "crew_work", KIND)
	local busy = if work > 0 then hands(self) * work else 0
	local bail = 0
	if busy > 0 then
		-- They plug the biggest hole first, and bail once all are plugged.
		local worst = nil
		for i, hold in holds do
			if hold.hole > 0 and (not worst or hold.hole > holds[worst].hole) then
				worst = i
			end
		end
		if worst then
			if Damage.patch(holds, worst, 0.0028 * (k.length / 10) * busy * dt) == 0 then
				game.emit_with("boats_patched", { hold = worst }, self)
			end
		else
			bail = 9 * busy
		end
	end
	-- Over on her side or upside down, a hole lets the air out of its hold,
	-- and the sea fills it from below wherever the hole is.
	local over_turned = up < 0.1
	local flow = Damage.step(k.ship, holds, function(i)
		local hold = holds[i]
		if hold.hole <= 0 then
			return -math.huge
		elseif over_turned then
			return hold.high + k.depth * 2
		end
		return hold.high + over(hold.side * k.beam * 0.45, hold.high, Damage.along(k.ship, i)) / lean
	end, rail / lean, if over_turned then nil else bail, dt)
	write(self, holds)
	put(self, "boats_hull.water", flow.full)
	local gain = flow.entering - flow.pumped
	-- A pump with nothing left to lift lifts nothing.
	put(self, "boats_hull.entering", if flow.total <= 0 then math.max(gain, 0) else gain)
	Aboard.flood(self, flow.total)
	local left = k.spare - flow.total
	put(self, "boats_hull.sinks", if left <= 0 then 0 elseif gain > 0.01 then math.min(left / gain, 36000) else -1)
	local under = left < 0 and over(0, k.depth / 2, 0) > k.depth * 0.5
	state(self, Damage.state(holds, flow, left / (k.volume * 1000), over_turned, under, was), was)
end

function on_tick(self, dt)
	if game.get(self, "boats_hull.size") == 0 then
		-- Measured as she comes into play, for everything aboard to read,
		-- and nothing else in that tick.
		figures(self)
		return
	end
	if not game.setting(self, "flooding", KIND) then
		return
	end
	local mine = (game.tick() + self) % FLOOD_EVERY == 0
	local wet = game.get(self, "boats_hull.water") > 0
	if not mine and not wet then
		return
	end
	local k = figures(self)
	local holds = read(self, k)
	local qx, qy, qz, qw = game.rotation(self)
	local bow_x, bow_y, bow_z = turned(0, 0, -1, qx, qy, qz, qw)
	local _, right_y = turned(1, 0, 0, qx, qy, qz, qw)
	local _, up = turned(0, 1, 0, qx, qy, qz, qw)
	if mine then
		local px, py, pz = game.position_xyz(self)
		flood(self, k, holds, dt * FLOOD_EVERY, px, py, pz, qx, qy, qz, qw, up)
	end
	if wet then
		-- The water aboard runs to the low side and the low end.
		local heel = math.deg(math.atan2(-right_y, up))
		local pitch = math.deg(math.asin(clamp(-bow_y, -1, 1)))
		local list, trim = Damage.moments(k.ship, holds, heel, pitch)
		local level = math.max(math.sqrt(bow_x * bow_x + bow_z * bow_z), 0.001)
		Aboard.lean(self, game.kind(self), list, trim, dt, bow_x / level, bow_z / level)
	end
end

function on_touch(self, other)
	local tough = game.setting(self, "toughness", KIND)
	local speed, x, y, z = game.touch_hit()
	if not speed or tough <= 0 or speed <= tough or not game.setting(self, "flooding", KIND) then
		return
	end
	local k = figures(self)
	-- A light thing makes a smaller hole than a pier does.
	local heavy = game.mass(other)
	local weight = if heavy > 0 then clamp(math.sqrt(heavy / (k.mass * 0.05)), 0.1, 1.5) else 1
	hole(self, k, x, y, z, Damage.hole_of(k.ship, speed, tough, weight))
end

function on_event(self, name, source)
	if name == "vehicle_put_back" or name == "boats_mend" then
		-- Afloat again: her holes are mended and her holds are dry.
		write(self, Damage.dry(figures(self).ship))
		put(self, "boats_hull.water", 0)
		put(self, "boats_hull.entering", 0)
		put(self, "boats_hull.sinks", -1)
		Aboard.flood(self, 0)
		state(self, 0, game.get(self, "boats_hull.state"))
	elseif not game.setting(self, "flooding", KIND) then
		return
	elseif name == "hit" then
		local _, x, y, z = game.event_hit()
		if x then
			hole(self, figures(self), x, y, z, game.setting(self, "shot_hole", KIND) / 10000)
		end
	elseif name == "boats_hole" then
		-- Any rule of the game's own holes her: { x, y, z, square_centimetres }.
		local at = game.event_data()
		if type(at) == "table" and tonumber(at.x) and tonumber(at.y) and tonumber(at.z) then
			hole(self, figures(self), at.x, at.y, at.z, (tonumber(at.square_centimetres) or 200) / 10000)
		end
	end
end
