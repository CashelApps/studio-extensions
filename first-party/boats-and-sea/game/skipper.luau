-- The skipper behaviour: the game sails the boat it is on. It rounds marks
-- in a race or on a round, keeps station by another boat, runs one down,
-- keeps away from one, or holds where it is. Under sail it works the wind
-- as a sailor does: it beats up to a mark in tacks, bears away to make
-- speed, and starts its engine when there is no wind to sail on. It looks
-- ahead for land, shoals and other boats and steers round them. It holds
-- the same helm a player does, so it sails no better than its boat can.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Sails = require(game.ReplicatedStorage["cashel-boats_and_sea-sails"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])

local KIND = "cashel.boats_and_sea.skipper"
-- It thinks this many ticks apart, and looks round it every few thoughts.
local EVERY, LOOKS = 5, 3
-- Where it looks for a clear way, in degrees off the way it wants, nearest
-- first, starboard before port as boats give way.
local WAYS = { 0, 18, -18, 38, -38, 62, -62, 90, -90, 125, -125 }

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

local function bearing_to(dx, dz)
	return math.deg(math.atan2(dx, -dz)) % 360
end

-- The objects the words name, in order: ids or names, split by commas.
local function named(words)
	local out = {}
	for word in string.gmatch(words, "[^,]+") do
		local name = string.match(word, "^%s*(.-)%s*$")
		local known, all = pcall(game.find_all, name)
		if known and #all > 0 then
			for _, one in all do
				table.insert(out, one)
			end
		elseif name ~= "" then
			local one = workspace:FindFirstChild(name)
			if one then
				table.insert(out, one)
			end
		end
	end
	return out
end

-- The boat it follows or chases: the one named, else the nearest a player
-- is aboard.
local function quarry(self, px, py, pz)
	local words = game.setting(self, "target", KIND)
	if words ~= "" then
		return named(words)[1]
	end
	local best, near = nil, math.huge
	local known, crew = pcall(game.objects, "boats_crew")
	for _, one in if known then crew else {} do
		local boat = game.get(one, "boats_crew.boat")
		if boat > 0 and boat ~= self and game.exists(boat) then
			local x, _, z = game.position_xyz(boat)
			local far = (x - px) ^ 2 + (z - pz) ^ 2
			if far < near then
				best, near = boat, far
			end
		end
	end
	return best
end

-- Where it wants to be, and how fast it wants to go there (0 to 1): nil
-- to lie where it is.
local function wants(self, mode, k, px, py, pz)
	local keep = game.setting(self, "distance", KIND)
	if mode == "round" then
		local marks = named(game.setting(self, "marks", KIND))
		local laps = game.setting(self, "laps", KIND)
		local lap = game.get(self, "boats_skipper.lap")
		if #marks == 0 or (laps > 0 and lap >= laps) then
			return nil
		end
		local at = game.get(self, "boats_skipper.mark") % #marks + 1
		local x, _, z = game.position_xyz(marks[at])
		local far = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
		if far < game.setting(self, "reach", KIND) then
			game.emit_with("boats_mark", { mark = at, lap = lap + 1 }, self)
			if at == #marks then
				lap += 1
				game.set(self, "boats_skipper.lap", lap)
				game.emit_with(if laps > 0 and lap >= laps then "boats_finished" else "boats_lap", { lap = lap }, self)
				if laps > 0 and lap >= laps then
					return nil
				end
			end
			game.set(self, "boats_skipper.mark", at % #marks)
			x, _, z = game.position_xyz(marks[at % #marks + 1])
		end
		return x, z, 1
	elseif mode == "hold" then
		local x, z = game.get(self, "boats_skipper.home")
		local far = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
		if far < keep then
			return nil
		end
		return x, z, clamp(far / (keep * 3), 0.25, 1)
	end
	local other = quarry(self, px, py, pz)
	if not other then
		return nil
	end
	local x, _, z = game.position_xyz(other)
	local vx, _, vz = game.velocity_xyz(other)
	local own_x, _, own_z = game.velocity_xyz(self)
	local dx, dz = x - px, z - pz
	local far = math.sqrt(dx * dx + dz * dz)
	if mode == "flee" then
		if far > keep then
			return nil
		end
		return px - dx, pz - dz, 1
	elseif mode == "chase" then
		-- It heads for where the other will be, not where it is.
		local speed = math.max(math.sqrt(own_x * own_x + own_z * own_z), 2)
		local lead = clamp(far / speed, 0, 12)
		return x + vx * lead, z + vz * lead, if far < keep then 0.4 else 1
	end
	-- Following, it makes for a place on the other's quarter and matches it.
	local heading = Aboard.heading(other)
	local a = math.rad(heading + 180)
	local tx, tz = x + math.sin(a) * keep, z - math.cos(a) * keep
	local gap = math.sqrt((tx - px) ^ 2 + (tz - pz) ^ 2)
	if gap < k.length and vx * vx + vz * vz < 0.5 then
		return nil
	end
	-- Near its place it steers as the other steers, not at the place.
	local ahead = clamp(k.length * 3 - gap, 0, k.length * 3)
	return tx - math.sin(a) * ahead, tz + math.cos(a) * ahead, clamp(0.35 + gap / (k.length * 5), 0, 1)
end

-- The heading nearest the one it wants with clear deep water ahead.
local function clear_way(self, k, px, py, pz, heading, way)
	local look = clamp(way * 9, 20, 90) + k.length
	local draft = k.depth * 0.5 + 0.8
	local first = k.length * 0.62
	local best, open = heading, -1
	for _, off in WAYS do
		local a = math.rad(heading + off)
		local dx, dz = math.sin(a), -math.cos(a)
		-- From just over the water at the bow, down to her keel's depth where
		-- the look ends: land and other boats stop it, and so do shoals.
		local hit, _, _, _, _, _, _, far = game.cast_ray(px + dx * first, py + 0.6, pz + dz * first, dx * look, -draft, dz * look)
		local room = if hit then far or 0 else look * 2
		if room >= look then
			return heading + off, off ~= 0
		elseif room > open then
			best, open = heading + off, room
		end
	end
	return best, true
end

function on_start(self)
	local x, _, z = game.position_xyz(self)
	game.set(self, "boats_skipper.home", x, z)
end

function on_tick(self, dt)
	if (game.tick() + self) % EVERY ~= 0 then
		return
	end
	local k = Aboard.of(self)
	local px, py, pz = game.position_xyz(self)
	local vx, _, vz = game.velocity_xyz(self)
	local way = math.sqrt(vx * vx + vz * vz)
	local mode = game.setting(self, "mode", KIND)
	local sails = Aboard.has(self, "boats_ship") and k.rig ~= "none"
	local x, z, pace = wants(self, mode, k, px, py, pz)
	local down = Aboard.has(self, "boats_hull") and game.get(self, "boats_hull.state") >= 4
	if not x or down or game.get(self, "boats_skipper.held") then
		game.set(self, "boats_skipper.under_way", false)
		game.drive(self, 0, 0, 0)
		if sails then
			game.set(self, "boats_ship.order", 0)
		end
		return
	end
	local distance = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
	local bearing = bearing_to(x - px, z - pz)
	local heading = Aboard.heading(self)
	local wind_x, wind_z = Aboard.wind(px, pz)
	local wind, from = Sea.from_vector(wind_x, wind_z)
	local rig = Sails.RIGS[k.rig]

	-- Under sail while there is wind for it; the engine takes over when there
	-- is not, or when it is asked for as well.
	local power = game.setting(self, "power", KIND)
	local sailing = sails and power ~= "engine" and wind > (if power == "sails" then 0.3 else 2)
	local tack = game.get(self, "boats_skipper.tack")
	local steer_for = bearing
	if sailing then
		steer_for, tack = Sails.heading_for(bearing, from, rig.upwind, tack, clamp(700 / math.max(distance, 8), 8, 40))
	end

	-- Round what is in the way.
	local swerve = game.get(self, "boats_skipper.swerve")
	if (game.tick() // EVERY + self) % LOOKS == 0 then
		local clear, blocked = clear_way(self, k, px, py, pz, steer_for, way)
		swerve = if blocked then Sea.turn(clear - steer_for) else 0
		if blocked and sailing and math.abs(Sea.turn(from - clear)) < rig.upwind then
			-- The clear way lies into the wind: it goes about.
			tack = -tack
		end
		game.set(self, "boats_skipper.swerve", swerve)
	end
	steer_for += swerve
	game.set(self, "boats_skipper.tack", tack)

	-- Aground or in irons, it backs off for a few seconds.
	local stuck = game.get(self, "boats_skipper.stuck")
	if way < 0.35 and stuck >= 0 then
		stuck += dt * EVERY
		if stuck > 9 then
			stuck = -5
		end
	else
		stuck = if stuck < 0 then math.min(stuck + dt * EVERY, 0) else 0
	end
	game.set(self, "boats_skipper.stuck", stuck)

	local off = Sea.turn(steer_for - heading)
	-- It meets the turn before it is round, so a heavy hull doesn't swing past.
	local _, turning = game.spin(self)
	local rudder = clamp(off / 28 + math.deg(turning) / 24, -1, 1)
	local throttle = 0
	if stuck < 0 then
		throttle, rudder = -0.8, -rudder
	elseif not sailing or power == "both" then
		throttle = pace * (if math.abs(off) > 70 then 0.55 else 1) * game.setting(self, "throttle", KIND)
	elseif way < 0.8 and math.abs(Sea.turn(from - heading)) < rig.upwind * 0.8 and power ~= "sails" then
		-- Caught head to wind: a touch of the engine brings her round.
		throttle = 0.5
	end
	if sails then
		game.set(self, "boats_ship.order", if sailing then math.max(pace, 0.3) else 0)
	end
	game.drive(self, throttle, rudder, 0)
	game.set(self, "boats_skipper.under_way", true)
	game.set(self, "boats_skipper.distance", math.min(distance, 1000000))
	game.set(self, "boats_skipper.steering", steer_for % 360)
end

function on_event(self, name)
	if name == "boats_restart" then
		game.set(self, "boats_skipper.mark", 0)
		game.set(self, "boats_skipper.lap", 0)
	end
end
