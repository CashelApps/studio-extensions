-- The boat behaviour: the thin layer between the plugin's own rules
-- (sea.luau, sails.luau, hulls.luau and damage.luau, which know nothing of
-- any game engine) and a Cashel boat. The engine floats, steers and drives
-- the hull; each tick this reads where the boat is and what the wind and
-- the sea do there, asks the rules, and gives back the pull of the sails,
-- the water aboard and the lean they make.
--
-- To carry the plugin to another engine, write this file again there.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Sails = require(game.ReplicatedStorage["cashel-boats_and_sea-sails"])
local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Damage = require(game.ReplicatedStorage["cashel-boats_and_sea-damage"])

local KIND = "cashel.boats_and_sea.boat"
-- Its holds fill in steps this many ticks apart, each boat on its own turn.
local FLOOD_EVERY = 4
-- How fast a boom swings, sail is set, and sheets are hauled by hand.
local SWING, HOIST, HAUL = 100, 0.45, 32

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

local function towards(from, to, most)
	return from + clamp(to - from, -most, most)
end

-- Turning by a quaternion, and back.
local function turned(x, y, z, qx, qy, qz, qw)
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end

local function unturned(x, y, z, qx, qy, qz, qw)
	return turned(x, y, z, -qx, -qy, -qz, qw)
end

-- What this boat is: its design read, and the few figures it sails by,
-- worked out once for each design and kept with the game.
local function known(design)
	local key = "boats.known." .. design
	local k = game.kept(key)
	if k then
		return k
	end
	local d = Hulls.read(design) or Hulls.make("sloop", {})
	local rig = Sails.RIGS[d.rig]
	local f = Hulls.facts(d, rig.high)
	local ship = Damage.ship(d, f.volume)
	k = {
		mass = f.mass, length = f.length, beam = f.beam, depth = f.depth, volume = f.volume, spare = f.spare, middle = f.middle,
		lever = f.lever, lean = f.lean, stands = f.stands, crew = f.crew, rig = d.rig, sail = d.sail, ship = ship,
	}
	game.keep(key, k)
	return k
end

-- The boat's own copy of one of its parts: the parts hang on it in the
-- scene under its id, and copies of a boat and of its parts come into play
-- together, in the same order.
local function part_of(self, id, name)
	local all = game.find_all(id .. "-" .. name)
	if #all < 2 then
		return all[1]
	end
	for i, boat in game.find_all(id) do
		if boat == self then
			return all[i]
		end
	end
	return nil
end

-- Who has the helm, nil for nobody.
local function helm(self, id)
	local seat = part_of(self, id, "helm")
	return seat and game.rider_of(seat)
end

local function phase(self, now, was)
	if now == was then
		return
	end
	game.set(self, "boats_ship.phase", now)
	if now == "fit" and was == "capsized" then
		game.emit("boats_righted", self)
	elseif now ~= "fit" then
		game.emit("boats_" .. now, self)
	end
end

-- Opens a hole where the world point is, `area` square metres, and tells
-- the game which hold took it.
local function hole(self, k, x, y, z, area)
	if area <= 0 or not game.setting(self, "flooding", KIND) then
		return
	end
	local px, py, pz = game.position_xyz(self)
	local qx, qy, qz, qw = game.rotation(self)
	local lx, ly, lz = unturned(x - px, y - py, z - pz, qx, qy, qz, qw)
	local holds = Damage.read(k.ship, game.get(self, "boats_ship.holds"))
	local index = Damage.hold_at(k.ship, lz)
	local side = if math.abs(lx) < k.beam * 0.2 then 0 elseif lx > 0 then 1 else -1
	Damage.breach(holds, index, area, clamp(ly, -k.depth / 2, k.depth / 2), side)
	game.set(self, "boats_ship.holds", Damage.write(holds))
	game.emit_with("boats_hit", { hold = index, side = side, square_centimetres = math.floor(area * 10000 + 0.5) }, self)
end

-- Sailing: answers the turning force the sails make, about the boat's own
-- fore-and-aft and side-to-side lines, newton metres.
local function sail(self, k, rider, left, dt, wx, wz, vx, vy, vz, heading, heel, mass)
	local mode = game.setting(self, "sailing", KIND)
	local rig = Sails.RIGS[k.rig]
	local felt, angle = Sea.apparent(wx, wz, vx, vz, heading)
	game.set(self, "boats_ship.wind", felt)
	game.set(self, "boats_ship.angle", angle)
	if k.rig == "none" or mode == "none" then
		return 0, 0
	end
	local order = game.get(self, "boats_ship.order")
	local sheet = game.get(self, "boats_ship.sheet")
	if rider then
		local _, ahead = game.stick(rider)
		if math.abs(ahead) > 0.3 then
			order = clamp(order + ahead * HOIST * dt, 0, 1)
			game.set(self, "boats_ship.order", order)
		end
	elseif left and order > 0 then
		order = math.max(order - HOIST * dt, 0)
		game.set(self, "boats_ship.order", order)
	end
	local best = Sails.best_sheet(k.rig, angle)
	if mode == "hands" then
		if rider then
			local haul = game.action_value(rider, game.setting(self, "sheet_out", KIND)) - game.action_value(rider, game.setting(self, "sheet_in", KIND))
			sheet = clamp(sheet + haul * HAUL * dt, rig.close, rig.out)
		end
	else
		sheet = towards(sheet, best, HAUL * dt)
	end
	-- The sail can't stand further out than the wind lies: there it streams
	-- and flaps.
	local side = if angle >= 0 then 1 else -1
	local boom = game.get(self, "boats_ship.boom")
	boom = towards(boom, -side * math.min(sheet, math.abs(angle)), SWING * dt)
	local pull = Sails.pull(k.rig, k.sail * order, felt, angle, sheet, heel)
	-- Halfway through a gybe the sail pulls nothing.
	local across = clamp(-boom * side / math.max(math.min(sheet, math.abs(angle)), 1), 0, 1)
	local set = order
	if mode == "auto" then
		-- The crew reefs to what the hull stands up to.
		local reef = Sails.reef_for(math.abs(pull.side) * k.lever, k.stands)
		set = towards(game.get(self, "boats_ship.set"), order * reef, HOIST * dt)
	end
	local share = if order > 0 then set / order * across else 0
	local drive, push = pull.drive * share, pull.side * share
	local ideal = Sails.pull(k.rig, k.sail * order, felt, angle, best, heel)
	game.set(self, "boats_ship.sheet", sheet)
	game.set(self, "boats_ship.boom", boom)
	game.set(self, "boats_ship.set", set)
	game.set(self, "boats_ship.fill", if order > 0 then pull.fill * across else 0)
	game.set(self, "boats_ship.trim", if ideal.drive > 1 then clamp(pull.drive / ideal.drive, 0, 1) else 1)
	if drive ~= 0 or push ~= 0 then
		-- Along the bow and square to it, level with the sea.
		local a = math.rad(heading)
		local bow_x, bow_z = math.sin(a), -math.cos(a)
		local go = dt / mass
		game.set_velocity_xyz(self, vx + (bow_x * drive - bow_z * push) * go, vy, vz + (bow_z * drive + bow_x * push) * go)
	end
	-- The pull high up leans it away from the wind, the crew sit out against
	-- it, and the drive presses its bow down.
	local out = k.crew * clamp(math.abs(heel) / 6, 0, 1) * (if heel >= 0 then 1 else -1)
	return push * k.lever - out, drive * k.lever
end

-- The people aboard who are working: `boats_crew` on a character says
-- which boat it is on and whether it has its hands full.
local function hands(self)
	local n = 0
	for _, one in game.objects("boats_crew") do
		if game.get(one, "boats_crew.boat") == self and game.get(one, "boats_crew.working") then
			n += 1
		end
	end
	return n
end

-- One turn at the holds: what comes in, what goes out, how she is.
local function flood(self, k, dt, px, py, pz, qx, qy, qz, qw, up)
	local was = game.get(self, "boats_ship.phase")
	local holds = Damage.read(k.ship, game.get(self, "boats_ship.holds"))
	local trouble = false
	for _, hold in holds do
		trouble = trouble or hold.water > 0 or hold.hole > 0
	end
	-- How far the sea stands over a place on the boat, square to its deck.
	local function over(x, y, z)
		local wx, wy, wz = turned(x, y, z, qx, qy, qz, qw)
		local top = game.water_at(px + wx, py + wy, pz + wz)
		return if top then top - (py + wy) else -math.huge
	end
	local rail = -math.huge
	for _, at in { -1, 1 } do
		rail = math.max(rail, over(at * k.beam * 0.47, k.depth / 2, 0))
	end
	if rail < 0 and not trouble then
		phase(self, if up < 0.1 then "capsized" else "fit", was)
		return
	end
	local lean = math.max(math.abs(up), 0.2)
	local work = game.setting(self, "crew_work", KIND)
	local busy = if work > 0 then hands(self) * work else 0
	local bail = 0
	if busy > 0 then
		-- Plugs the holes first, the lowest hold's before the rest, then
		-- bails.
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
	local flow = Damage.step(k.ship, holds, function(i)
		local hold = holds[i]
		if hold.hole <= 0 then
			return -math.huge
		end
		return hold.high + over(hold.side * k.beam * 0.45, hold.high, Damage.along(k.ship, i)) / lean
	end, rail / lean, bail, dt)
	game.set(self, "boats_ship.holds", Damage.write(holds))
	game.set(self, "boats_ship.water", flow.full)
	local gain = flow.entering - flow.pumped
	game.set(self, "boats_ship.entering", gain)
	game.set(self, "car.flooded", flow.total)
	local left = k.spare - flow.total
	game.set(self, "boats_ship.sinks", if left <= 0 then 0 elseif gain > 0.01 then math.min(left / gain, 36000) else -1)
	local holed = false
	for _, hold in holds do
		holed = holed or hold.hole > 0
	end
	local now
	if left < 0 and over(0, k.depth / 2, 0) > k.depth * 0.5 then
		now = "sunk"
	elseif up < 0.1 then
		now = "capsized"
	elseif left < k.volume * 1000 * 0.12 then
		now = "sinking"
	elseif flow.full > 0.03 or (was == "flooding" and flow.full > 0.005) then
		now = "flooding"
	elseif holed then
		now = "holed"
	else
		now = "fit"
	end
	phase(self, now, was)
	return
end

-- Left with nobody at the helm, her sails down and her way lost, she lies
-- to her anchor: free to swing and ride the waves, held within a boat's
-- length of where it was dropped.
local function moor(self, k, left, dt, px, pz, vx, vy, vz)
	local line = game.get(self, "boats_ship.anchor")
	if not left then
		if line ~= "" then
			game.set(self, "boats_ship.anchor", "")
		end
		return
	end
	if game.get(self, "boats_ship.set") > 0 then
		return
	end
	if line == "" then
		if vx * vx + vz * vz < 2.25 then
			game.set(self, "boats_ship.anchor", string.format("%.2f %.2f", px, pz))
		end
		return
	end
	local ax, az = string.match(line, "^(%S+) (%S+)$")
	local dx, dz = tonumber(ax) - px, tonumber(az) - pz
	local far = math.sqrt(dx * dx + dz * dz)
	local slack = k.length * 0.5
	local pull = clamp((far - slack) / slack, 0, 2) * 0.5
	local slow = math.exp(-dt * 0.35)
	if far > 40 + 4 * k.length then
		-- Carried off, by the game or a tow: it drops again where it is.
		game.set(self, "boats_ship.anchor", "")
		return
	end
	local ux, uz = if far > 0 then dx / far else 0, if far > 0 then dz / far else 0
	game.set_velocity_xyz(self, vx * slow + ux * pull * dt, vy, vz * slow + uz * pull * dt)
end

-- Turns her spars and fills her sails to match, only when they moved.
local function dress(self, id, k, look, was_boom, was_fill, was_set)
	local boom, fill, set = game.get(self, "boats_ship.boom"), game.get(self, "boats_ship.fill"), game.get(self, "boats_ship.set")
	local wind = game.get(self, "boats_ship.wind")
	local function stepped(x, step)
		return math.floor(x / step + 0.5) * step
	end
	local swung = stepped(boom, 0.5) ~= stepped(was_boom, 0.5)
	local filled = stepped(fill, 0.04) ~= stepped(was_fill, 0.04) or stepped(set, 0.02) ~= stepped(was_set, 0.02)
	if not swung and not filled and game.tick() % 60 ~= 1 then
		return
	end
	local sheet = game.get(self, "boats_ship.sheet")
	local side = if boom <= 0 then 1 else -1
	for i, piece in look do
		local it = part_of(self, id, piece.name)
		if it then
			local yaw = 0
			if piece.turn == "boom" then
				yaw = boom
			elseif piece.turn == "jib" then
				yaw = boom * 0.6
			elseif piece.turn == "yard" then
				yaw = side * (90 - sheet) * math.min(math.abs(boom) / 20, 1)
			end
			local a, l = math.rad(yaw) / 2, math.rad(piece.lean) / 2
			local sa, ca, sl, cl = math.sin(a), math.cos(a), math.sin(l), math.cos(l)
			if piece.turn ~= "" then
				game.set_rotation(it, sl * ca, cl * sa, sl * sa, cl * ca)
			end
			if piece.sail then
				local full = stepped(fill, 0.04)
				local flap = stepped((1 - full) * clamp(wind / 9, 0, 1), 0.1)
				game.set_shader_parameter(it, "wind", if piece.turn == "yard" then full else -side * full, flap, i * 1.7, math.max(stepped(set, 0.02), 0.02))
			end
		end
	end
end

function on_tick(self, dt)
	local design = game.setting(self, "design", KIND)
	local k = known(design)
	local id = game.kind(self)
	local px, py, pz = game.position_xyz(self)
	local qx, qy, qz, qw = game.rotation(self)
	local vx, vy, vz = game.velocity_xyz(self)
	-- Which way her bow, her right side and her deck point.
	local bow_x, bow_y, bow_z = turned(0, 0, -1, qx, qy, qz, qw)
	local right_x, right_y, right_z = turned(1, 0, 0, qx, qy, qz, qw)
	local _, up = turned(0, 1, 0, qx, qy, qz, qw)
	local heading = math.deg(math.atan2(bow_x, -bow_z)) % 360
	local heel = math.deg(math.atan2(-right_y, up))
	game.set(self, "boats_ship.heel", heel)
	game.set(self, "boats_ship.speed", vx * bow_x + vz * bow_z)

	local rider = helm(self, id)
	local left = not rider and not game.has(self, "boats_skipper") and game.setting(self, "moors", KIND)
	local aboard = game.get(self, "boats_ship.water") * k.ship.each * k.ship.holds
	local boom, fill, set = game.get(self, "boats_ship.boom"), game.get(self, "boats_ship.fill"), game.get(self, "boats_ship.set")
	local wind_x, _, wind_z = game.wind()
	local list, trim = sail(self, k, rider, left, dt, wind_x, wind_z, vx, vy, vz, heading, heel, k.mass + aboard)
	moor(self, k, left, dt, px, pz, vx, vy, vz)

	if game.setting(self, "flooding", KIND) then
		if (game.tick() + self) % FLOOD_EVERY == 0 then
			flood(self, k, dt * FLOOD_EVERY, px, py, pz, qx, qy, qz, qw, up)
		end
		if aboard > 0 then
			-- The water aboard runs to the low side and the low end.
			local pitch = math.deg(math.asin(clamp(-bow_y, -1, 1)))
			local over, down = Damage.moments(k.ship, Damage.read(k.ship, game.get(self, "boats_ship.holds")), heel, pitch)
			list += over
			trim += down
		end
	end
	if list ~= 0 or trim ~= 0 then
		local keel = part_of(self, id, "keel")
		if keel then
			game.push_spin(keel, (bow_x * list - right_x * trim) * dt, (bow_y * list - right_y * trim) * dt, (bow_z * list - right_z * trim) * dt)
		end
	end
	local look = game.kept("boats.look." .. design)
	if look then
		dress(self, id, k, look, boom, fill, set)
	end
end

function on_touch(self, other)
	local tough = game.setting(self, "toughness", KIND)
	local speed, x, y, z = game.touch_hit()
	if not speed or tough <= 0 or speed <= tough then
		return
	end
	local k = known(game.setting(self, "design", KIND))
	-- A light thing makes a smaller hole than a pier does.
	local heavy = game.mass(other)
	local weight = if heavy > 0 then clamp(math.sqrt(heavy / (k.mass * 0.05)), 0.1, 1.5) else 1
	hole(self, k, x, y, z, Damage.hole_of(k.ship, speed, tough, weight))
end

function on_event(self, name, source)
	if name == "vehicle_put_back" or name == "boats_mend" then
		-- Afloat again: her holes are mended and her holds are dry.
		local k = known(game.setting(self, "design", KIND))
		game.set(self, "boats_ship.holds", Damage.write(Damage.dry(k.ship)))
		game.set(self, "boats_ship.water", 0)
		game.set(self, "boats_ship.entering", 0)
		game.set(self, "boats_ship.sinks", -1)
		game.set(self, "car.flooded", 0)
		phase(self, "fit", game.get(self, "boats_ship.phase"))
	elseif name == "hit" then
		local k = known(game.setting(self, "design", KIND))
		local _, x, y, z = game.event_hit()
		if x then
			hole(self, k, x, y, z, game.setting(self, "shot_hole", KIND) / 10000)
		end
	elseif name == "boats_hole" then
		-- Any rule of the game's own holes her: { x, y, z, square_centimetres }.
		local at = game.event_data()
		if type(at) == "table" and tonumber(at.x) and tonumber(at.y) and tonumber(at.z) then
			local k = known(game.setting(self, "design", KIND))
			hole(self, k, at.x, at.y, at.z, (tonumber(at.square_centimetres) or 200) / 10000)
		end
	end
end
