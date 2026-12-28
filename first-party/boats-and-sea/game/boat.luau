-- The boat behaviour: the thin layer between the plugin's own rules
-- (sea.luau, sails.luau and hulls.luau, which know nothing of any game
-- engine) and a Cashel boat. The engine floats, steers and drives the
-- hull; each tick this reads where the boat is and what the wind does
-- there, asks the rules, and gives back the pull of the sails and the lean
-- they make. Its holes and the water aboard are hull.luau's.
--
-- To carry the plugin to another engine, write this file and the others
-- that call `game` again there: README.md lists them under "The Cashel
-- layer".

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Sails = require(game.ReplicatedStorage["cashel-boats_and_sea-sails"])
local Dress = require(game.ReplicatedStorage["cashel-boats_and_sea-dress"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local KIND = Aboard.BOAT
local turned, part_of = Aboard.turned, Aboard.part_of
-- How fast a boom swings, sail is set, and sheets are hauled by hand.
local SWING, HOIST, HAUL = 100, 0.45, 32
-- A boat on the bottom, by its place in damage.luau's states.
local SUNK = 4
-- How many pieces of her look a boat hangs in a tick.
local HANGS = 2

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

local function towards(from, to, most)
	return from + clamp(to - from, -most, most)
end

-- Sailing: answers the turning force the sails make, about the boat's own
-- fore-and-aft and side-to-side lines, newton metres.
local function sail(self, k, rider, left, dt, wx, wz, vx, vy, vz, heading, heel, mass)
	local mode = game.setting(self, "sailing", KIND)
	local rig = Sails.RIGS[k.rig]
	local felt, angle = Sea.apparent(wx, wz, vx, vz, heading)
	put(self, "boats_ship.wind", felt)
	put(self, "boats_ship.angle", angle)
	if k.rig == "none" or mode == "none" then
		return 0, 0
	end
	local order = game.get(self, "boats_ship.order")
	local sheet = game.get(self, "boats_ship.sheet")
	if rider then
		local _, ahead = game.stick(rider)
		ahead += Aboard.press(rider, "forward") - Aboard.press(rider, "back")
		if math.abs(ahead) > 0.3 then
			order = clamp(order + clamp(ahead, -1, 1) * HOIST * dt, 0, 1)
			put(self, "boats_ship.order", order)
		end
	elseif left and order > 0 then
		order = math.max(order - HOIST * dt, 0)
		put(self, "boats_ship.order", order)
	end
	local best = Sails.best_sheet(k.rig, angle)
	if mode == "hands" and rider then
		local haul = Aboard.press(rider, game.setting(self, "sheet_out", KIND)) - Aboard.press(rider, game.setting(self, "sheet_in", KIND))
		sheet = clamp(sheet + haul * HAUL * dt, rig.close, rig.out)
	else
		-- A crew trims for the player, and for a skipper of the game's own.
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
		-- The crew reefs to what the hull stands up to, by the pull of the
		-- sails upright: she isn't let lean over to spill the wind.
		local upright = Sails.pull(k.rig, k.sail * order, felt, angle, sheet, 0)
		local reef = Sails.reef_for(Sails.strain(upright) * k.lever, k.stands)
		set = towards(game.get(self, "boats_ship.set"), order * reef, HOIST * dt)
	end
	local share = if order > 0 then set / order * across else 0
	local drive, push = pull.drive * share, pull.side * share
	local ideal = Sails.pull(k.rig, k.sail * order, felt, angle, best, heel)
	put(self, "boats_ship.sheet", sheet)
	put(self, "boats_ship.boom", boom)
	put(self, "boats_ship.set", set)
	put(self, "boats_ship.fill", if order > 0 then pull.fill * across else 0)
	put(self, "boats_ship.trim", if ideal.drive > 1 then clamp(pull.drive / ideal.drive, 0, 1) else 1)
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

-- Whether her engine rests while a player sails her: a boat with sails makes
-- her way by them, and her engine is for a calm, for going astern, and to
-- bring her bow round when she is caught head to wind.
local function rests(self, k, rider, speed)
	if not rider or k.rig == "none" or game.get(self, "boats_ship.order") <= 0.01 or game.setting(self, "sailing", KIND) == "none" or game.setting(self, "engine_helps", KIND) then
		return false
	end
	local across = game.stick(rider)
	across += Aboard.press(rider, "right") - Aboard.press(rider, "left")
	local caught = Sails.caught(k.rig, game.get(self, "boats_ship.angle"), speed, k.length, math.abs(across) > 0.3)
	return game.get(self, "boats_ship.wind") > 1.5 and not caught
end

-- Rests her engine or lets it run, by the game's own `car` state.
local function engine(self, resting)
	local starts = Aboard.get(self, "car.starts")
	if starts == nil then
		return
	end
	if starts == resting then
		Aboard.set(self, "car.starts", not resting)
	end
	local running = Aboard.get(self, "car.engine")
	if resting and running == true then
		Aboard.set(self, "car.engine", false)
	elseif resting and running ~= "off" and type(running) == "string" then
		Aboard.set(self, "car.engine", "off")
	end
end

-- The water her hull drags round with it slows her rolling and pitching,
-- and a hull up on top of the water rides on its own speed, which holds it
-- level, off the back of a wave too: the turning forces of both, newton
-- metres, to starboard and bow down. `ahead_x`, `ahead_z` is the way she
-- heads, level.
local function steady(self, k, speed, heel, mass, bow_y, ahead_x, ahead_z)
	local x, _, z = game.spin(self)
	local up = if k.planing > 0 then math.min((speed / k.planing) ^ 2, 1) else 0
	local wide, long = mass * (0.4 * k.beam) ^ 2, mass * (0.25 * k.length) ^ 2
	local list = -wide * (0.5 + 3 * up) * (x * ahead_x + z * ahead_z)
	local trim = long * (0.3 + 1.7 * up) * (z * ahead_x - x * ahead_z)
	if up > 0 and math.abs(heel) < 90 then
		list -= mass * 9.81 * 0.3 * k.beam * up * math.sin(math.rad(heel))
		trim += mass * 9.81 * 0.12 * k.length * up * bow_y
	end
	return list, trim
end

-- How she lies when left: free, to her anchor, or made fast alongside.
local FREE, ANCHORED, FAST = 0, 1, 2
-- How far from her side her crew looks for something to tie her to, metres.
local STEP = 1.2

-- Whether a jetty, a quay or a bank stands within a step of her side, for
-- lines to hold her to: `right_x`, `right_z` is the way her right side
-- faces, level.
local function alongside(k, px, py, pz, right_x, right_z)
	for _, along in { 0, 0.25, -0.25 } do
		local mid_x, mid_z = px + right_z * along * k.length, pz - right_x * along * k.length
		for side = -1, 1, 2 do
			local out = side * (k.beam / 2 + STEP)
			if game.cast_ray(mid_x + right_x * out, py + 4, mid_z + right_z * out, 0, -4, 0) then
				return true
			end
		end
	end
	return false
end

-- Left with nobody at the helm, her sails down and her way lost, she stays
-- where she was left. Beside a jetty or a quay she is made fast: her lines
-- hold her to her berth and to her heading, so whoever comes back can step
-- aboard. Out on open water she lies to her anchor: free to swing and ride
-- the waves, held within a boat's length of where it was dropped. Answers
-- the turning force of her lines, newton metres, about the way up, and
-- whether this is the tick she was moored, which is work enough for it.
local function moor(self, k, left, dt, px, py, pz, vx, vy, vz, heading, mass)
	local lies, held = game.get(self, "boats_ship.moored")
	if not left then
		if lies ~= FREE then
			put(self, "boats_ship.moored", FREE, 0)
		end
		return 0, false
	end
	if game.get(self, "boats_ship.set") > 0 then
		return 0, false
	end
	if lies == FREE then
		if vx * vx + vz * vz < 2.25 then
			local a = math.rad(heading)
			local fast = alongside(k, px, py, pz, math.cos(a), math.sin(a))
			put(self, "boats_ship.moored", if fast then FAST else ANCHORED, heading)
			put(self, "boats_ship.anchor", px, pz)
			return 0, true
		end
		return 0, false
	end
	local ax, az = game.get(self, "boats_ship.anchor")
	local dx, dz = ax - px, az - pz
	local far = math.sqrt(dx * dx + dz * dz)
	if far > (if lies == FAST then k.length else 40 + 4 * k.length) then
		-- Carried off, by the game or a tow: she is moored again where she is.
		put(self, "boats_ship.moored", FREE, 0)
		return 0, false
	end
	local slack, give, slows = k.length * 0.5, k.length * 0.5, 0.35
	if lies == FAST then
		slack, give, slows = 0.15, 0.5, 1.2
	end
	local pull = clamp((far - slack) / give, 0, 2) * 0.5
	local slow = math.exp(-dt * slows)
	local ux, uz = if far > 0 then dx / far else 0, if far > 0 then dz / far else 0
	game.set_velocity_xyz(self, vx * slow + ux * pull * dt, vy, vz * slow + uz * pull * dt)
	if lies ~= FAST then
		return 0, false
	end
	local off = math.rad((heading - held + 180) % 360 - 180)
	local _, turning = game.spin(self)
	return mass * k.length * k.length / 12 * (0.6 * off - 1.2 * turning), false
end

-- What the rules need to know of her, worked out from her design on her
-- first tick and kept in her own state.
local function rate(self, design)
	local k = Aboard.known(design)
	put(self, "boats_ship.stands", k.lever, k.stands)
	put(self, "boats_ship.makes", k.sail, k.crew)
	put(self, "boats_ship.goes", k.planing, table.find(Sails.NAMES, k.rig) or 1)
end

-- The same, read back on every tick after.
local function figures(self, planing, rig)
	local lever, stands = game.get(self, "boats_ship.stands")
	local area, crew = game.get(self, "boats_ship.makes")
	local size = Aboard.of(self)
	return {
		length = size.length, beam = size.beam, mass = size.mass, lever = lever, stands = stands, crew = crew,
		sail = area, planing = planing, rig = Sails.NAMES[rig],
	}
end

-- A boat that came into play after the game began puts on the look the
-- world maker cut for her design (dress.luau), a few pieces a tick. One
-- whose design it wasn't told of stays the plain blocks she is made of.
local function fit_out(self, id, design, hung)
	local look = Dress.look(design)
	if not (look and workspace:FindFirstChild(Dress.pattern(design, 1))) then
		print(`Boats and Sea: {id} came into play and her design, "{design}", wasn't drawn as the game began, so she shows as plain blocks. Run the Dockyard's fix_boats, or add her design to Boats to come.`)
		put(self, "boats_ship.hung", Dress.done(self))
		return
	end
	local last = math.min(hung + HANGS, #look)
	if hung == 0 then
		-- Taking the blocks off is most of a tick's work.
		Dress.bare(self, id)
		last = 1
	end
	for i = hung + 1, last do
		local pattern = workspace:FindFirstChild(Dress.pattern(design, i))
		if pattern then
			Dress.wear(self, id, pattern, Dress.piece(look[i]))
		end
	end
	put(self, "boats_ship.hung", if last == #look then Dress.done(self) else last)
end

local function stepped(x, step)
	return math.floor(x / step + 0.5) * step
end

-- Turns her spars and fills her sails to match, only when they moved, or
-- when `was_boom` is nil: as she is first dressed, her sails still full.
local function trim_look(self, id, design, was_boom, was_fill, was_set)
	local boom, fill, set = game.get(self, "boats_ship.boom"), game.get(self, "boats_ship.fill"), game.get(self, "boats_ship.set")
	local wind = game.get(self, "boats_ship.wind")
	local swung = not was_boom or stepped(boom, 0.5) ~= stepped(was_boom, 0.5)
	local filled = swung or stepped(fill, 0.04) ~= stepped(was_fill, 0.04) or stepped(set, 0.02) ~= stepped(was_set, 0.02)
	if not swung and not filled and (game.tick() + self) % 60 ~= 1 then
		return
	end
	local sheet = game.get(self, "boats_ship.sheet")
	local side = if boom <= 0 then 1 else -1
	local full = stepped(fill, 0.04)
	local flap = stepped((1 - full) * clamp(wind / 9, 0, 1), 0.1)
	local up = math.max(stepped(set, 0.02), 0.02)
	-- A gaff lies down on the boom with the last of its sail (sail.glsl).
	local peaked = math.min(up * 4, 1)
	for _, piece in Dress.spars(design) do
		local it = part_of(self, id, piece.name)
		if not it then
			continue
		end
		local yaw = 0
		if piece.turn == "boom" then
			yaw = boom
		elseif piece.turn == "jib" then
			yaw = boom * 0.6
		elseif piece.turn == "yard" then
			yaw = side * (90 - sheet) * math.min(math.abs(boom) / 20, 1)
		end
		if piece.turn ~= "" then
			local at, mid, lean = piece.at, piece.mid, piece.lean
			if piece.drops > 0 then
				lean = piece.peak - math.deg(math.atan(math.tan(math.rad(piece.peak)) * peaked))
			end
			local a, l = math.rad(yaw) / 2, math.rad(lean) / 2
			local sa, ca, sl, cl = math.sin(a), math.cos(a), math.sin(l), math.cos(l)
			local qx, qy, qz, qw = sl * ca, cl * sa, -sl * sa, cl * ca
			-- It turns about where it hangs, and is drawn about its middle.
			local x, y, z
			if piece.drops > 0 then
				local over = mid[2] - piece.drops
				x, y, z = turned(mid[1], over * peaked + piece.drops * up, mid[3], 0, sa, 0, ca)
			else
				x, y, z = turned(mid[1], mid[2], mid[3], qx, qy, qz, qw)
			end
			game.set_rotation(it, qx, qy, qz, qw)
			game.set_position_xyz(it, at[1] + x, at[2] + y, at[3] + z)
		end
		if piece.sail then
			game.set_shader_parameter(it, "wind", if piece.turn == "yard" then full else -side * full, flap, piece.i * 1.7, up)
		end
	end
end

function on_tick(self, dt)
	local design = game.setting(self, "design", KIND)
	local id = game.kind(self)
	local hung = game.get(self, "boats_ship.hung")
	if hung < Dress.ALL then
		-- A moment's work of its own: she sails once she is dressed.
		fit_out(self, id, design, hung)
		return
	end
	local planing, rig = game.get(self, "boats_ship.goes")
	if rig == 0 then
		-- So is this. Nobody has set her sails yet, so they come down.
		rate(self, design)
		trim_look(self, id, design)
		return
	end
	local k = figures(self, planing, rig)
	local px, py, pz = game.position_xyz(self)
	local qx, qy, qz, qw = game.rotation(self)
	local vx, vy, vz = game.velocity_xyz(self)
	-- Which way her bow points, and how her right side and her deck lie.
	local bow_x, bow_y, bow_z = turned(0, 0, -1, qx, qy, qz, qw)
	local _, right_y = turned(1, 0, 0, qx, qy, qz, qw)
	local _, up = turned(0, 1, 0, qx, qy, qz, qw)
	local heading = math.deg(math.atan2(bow_x, -bow_z)) % 360
	local heel = math.deg(math.atan2(-right_y, up))
	put(self, "boats_ship.heel", heel)
	local speed = vx * bow_x + vz * bow_z
	put(self, "boats_ship.speed", speed)

	local rider = Aboard.helm(self, id)
	local left = not rider and hung == Dress.ALL and game.setting(self, "moors", KIND)
	local aboard = Aboard.flooded(self)
	local boom, fill, set = game.get(self, "boats_ship.boom"), game.get(self, "boats_ship.fill"), game.get(self, "boats_ship.set")
	local wind_x, wind_z = Aboard.wind(px, pz)
	if Aboard.get(self, "boats_hull.state") == SUNK then
		-- There is no wind down there.
		wind_x, wind_z = 0, 0
	end
	local list, trim = sail(self, k, rider, left, dt, wind_x, wind_z, vx, vy, vz, heading, heel, k.mass + aboard)
	engine(self, rests(self, k, rider, speed))
	local turn, moored = moor(self, k, left, dt, px, py, pz, vx, vy, vz, heading, k.mass + aboard)
	local ahead_x, ahead_z = math.sin(math.rad(heading)), -math.cos(math.rad(heading))
	local held_list, held_trim = steady(self, k, speed, heel, k.mass + aboard, bow_y, ahead_x, ahead_z)
	Aboard.lean(self, id, list + held_list, trim + held_trim, dt, ahead_x, ahead_z, turn)
	if not moored then
		trim_look(self, id, design, boom, fill, set)
	end
end
