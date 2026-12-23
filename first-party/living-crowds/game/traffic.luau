-- Traffic (cashel.living-crowds): keeps a number of cars on the roads
-- round every player, or round its own object in a game where no player
-- has a body, made from the game's own car templates. The cars drive
-- themselves with the engine's drivers; this only decides how many there
-- are, puts new ones on a lane out of sight, and takes away the ones left
-- far behind.

local Players = game:GetService("Players")

-- How many places it tries for a new car at each look.
local TRIES = 4
-- Lanes are looked for this far above and below the player too, for
-- towns on hills.
local HEIGHTS = { 0, 8, -8, 18, -18 }

local function players()
	local places = {}
	for _, player in Players:GetPlayers() do
		local body = player.Character
		if body then
			local x, y, z = game.position_xyz(body)
			table.insert(places, { x, y, z })
		end
	end
	return places
end

local function nearest(places, x, z)
	local best = math.huge
	for _, at in ipairs(places) do
		best = math.min(best, (at[1] - x) ^ 2 + (at[2] - z) ^ 2)
	end
	return math.sqrt(best)
end

-- "taxi 1, van 2" as a list with their shares added up.
local function cars_of(text)
	local cars, all = {}, 0
	for id, share in string.gmatch(text, "([^%s,]+)%s*([%d%.]*)") do
		all += tonumber(share) or 1
		table.insert(cars, { id = id, up_to = all })
	end
	return cars, all
end

-- The share of the cars out at `hour`, running evenly between the points
-- of "8 1, 23 0.1" and round midnight.
local function share_at(text, hour)
	local first, before, after
	local last
	for at, share in string.gmatch(text, "([%d%.]+)%s+([%d%.]+)") do
		local point = { tonumber(at) or 0, tonumber(share) or 0 }
		first = first or point
		last = point
		if point[1] <= hour then
			before = point
		elseif after == nil then
			after = point
		end
	end
	if first == nil then
		return 1
	end
	local from = if before then before[1] else last[1] - 24
	local to = if after then after[1] else first[1] + 24
	before, after = before or last, after or first
	if to - from < 0.001 then
		return before[2]
	end
	return before[2] + (after[2] - before[2]) * (hour - from) / (to - from)
end

function on_tick(self, dt)
	local key = "traffic " .. self
	local cars = game.kept(key) or {}
	local look = (game.tick() + self) % game.setting(self, "every") == 0
	local changed = false

	-- A copy has a handle that lasts from the tick after it is made.
	for _, car in ipairs(cars) do
		if car.at then
			local best = 4
			for _, found in ipairs(game.find_all(car.kind)) do
				local taken = false
				for _, other in ipairs(cars) do
					taken = taken or other.object == found
				end
				local x, y, z = game.position_xyz(found)
				local away = math.sqrt((x - car.at[1]) ^ 2 + (y - car.at[2]) ^ 2 + (z - car.at[3]) ^ 2)
				if not taken and away < best then
					car.object, best = found, away
				end
			end
			car.at = nil
			changed = true
		end
	end
	if not look then
		if changed then
			game.keep(key, cars)
		end
		return
	end

	local places = players()
	if #places == 0 then
		-- Nobody has a body, as in a game seen from above: round this object.
		places = { { game.position_xyz(self) } }
	end
	local near = game.setting(self, "near")
	local far = math.max(game.setting(self, "far"), near + 20)
	local staying = {}
	for _, car in ipairs(cars) do
		if car.object and game.exists(car.object) then
			local x, _, z = game.position_xyz(car.object)
			-- A car somebody took is beside them, so it stays.
			if nearest(places, x, z) > far * 1.25 then
				game.despawn(car.object)
				changed = true
			else
				table.insert(staying, car)
			end
		else
			changed = true
		end
	end

	local kinds, all = cars_of(game.setting(self, "cars"))
	local share = math.clamp(share_at(game.setting(self, "hours"), game.lighting("clock_time")), 0, 1)
	local want = math.floor(game.setting(self, "most") * share + 0.5)
	if #kinds > 0 and #staying < want then
		for _ = 1, TRIES do
			local at = places[game.random(#places)]
			local turn = game.random() * 2 * math.pi
			local away = near + game.random() * (far - near)
			local x, z = at[1] + math.cos(turn) * away, at[3] + math.sin(turn) * away
			local lane, along
			for _, up in ipairs(HEIGHTS) do
				lane, along = game.lane_at(x, at[2] + up, z, nil, nil, nil, 45, "cars")
				if lane then
					break
				end
			end
			if lane then
				local px, py, pz, dx, _, dz = game.lane_point(lane, along)
				local clear = nearest(places, px, pz) >= near
				for _, car in ipairs(staying) do
					local cx, _, cz
					if car.at then
						cx, cz = car.at[1], car.at[3]
					else
						cx, _, cz = game.position_xyz(car.object)
					end
					clear = clear and (cx - px) ^ 2 + (cz - pz) ^ 2 > 144
				end
				if clear then
					local pick = game.random() * all
					local kind = kinds[#kinds].id
					for _, one in ipairs(kinds) do
						if pick <= one.up_to then
							kind = one.id
							break
						end
					end
					-- The turn about up that points -z, the way cars face, down
					-- the lane.
					local half = math.atan2(-dx, -dz) / 2
					local copy = game.spawn_xyz(kind, px, py + 0.6, pz, 0, math.sin(half), 0, math.cos(half))
					local speed = game.setting(self, "speed")
					if speed > 0 then
						game.set_velocity_xyz(copy, dx * speed, 0, dz * speed)
					end
					table.insert(staying, { kind = kind, at = { px, py + 0.6, pz } })
					changed = true
					break
				end
			end
		end
	end
	if changed then
		game.keep(key, staying)
	end
end
