-- Traffic (cashel.living-crowds): keeps a number of cars on the roads
-- round every player, or round its own object in a game where no player
-- has a body, made from the game's own car templates. The cars drive
-- themselves with the engine's drivers; this only decides how many there
-- are, puts new ones on a lane out of sight, and takes away the ones left
-- far behind.
--
-- The work is spread out, so it fits a game with many players too. Every
-- `every` ticks it sees to a few of the cars, and a tick later it puts out
-- one more if there is room.

local Players = game:GetService("Players")

-- How many of the cars it sees to at each look.
local TENDS = 12
-- How many places it tries for a new car at each look.
local TRIES = 4
-- Every other place it tries is this far above or below the player, for
-- towns on hills.
local HEIGHTS = { 8, -8, 18, -18 }
-- How far ahead of a new car and behind it the lane is to be empty.
local ROOM = 9

-- Long lists are remembered as text, two characters for each number, and
-- used as queues: a few numbers are taken off the front at each look, and
-- those still wanted go on the end. Keeping them as tables and reading them
-- all every time would cost many times as much.
local HALF = 65536
-- The first of the characters it uses, past those no text may hold.
local FIRST = 0xE000

local function packed(numbers)
	local characters = {}
	for i, number in ipairs(numbers) do
		characters[i * 2 - 1] = FIRST + number // HALF
		characters[i * 2] = FIRST + number % HALF
	end
	return utf8.char(table.unpack(characters))
end

-- The first `many` numbers of a remembered list, and the rest of it.
local function front(text, many)
	local cut = utf8.offset(text, many * 2 + 1) or #text + 1
	local numbers = {}
	if cut > 1 then
		local characters = { utf8.codepoint(text, 1, cut - 1) }
		for i = 1, #characters, 2 do
			table.insert(numbers, (characters[i] - FIRST) * HALF + characters[i + 1] - FIRST)
		end
	end
	return numbers, string.sub(text, cut)
end

local function count(text)
	return utf8.len(text) // 2
end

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

-- A copy has a handle that lasts from the tick after it is made: it is the
-- newest of its kind beside where it was put. Nil when the game has taken
-- it away again already.
local function made_as(new)
	local all = game.find_all(new.kind)
	for i = #all, 1, -1 do
		local x, y, z = game.position_xyz(all[i])
		if (x - new.x) ^ 2 + (y - new.y) ^ 2 + (z - new.z) ^ 2 < 4 ^ 2 then
			return all[i]
		end
	end
	return nil
end

-- Takes away whichever of the first few cars every player has left behind,
-- and gives the cars still out. A car somebody took is beside them, so it
-- stays.
local function look_after(cars, places, far)
	local some, rest = front(cars, TENDS)
	local staying = {}
	for _, car in ipairs(some) do
		if game.exists(car) then
			local x, _, z = game.position_xyz(car)
			if nearest(places, x, z) > far then
				game.despawn(car)
			else
				table.insert(staying, car)
			end
		end
	end
	return rest .. packed(staying)
end

-- Where the players are, or this object where nobody has a body, as in a
-- game seen from above.
local function middles(self)
	local places = players()
	if #places == 0 then
		places = { { game.position_xyz(self) } }
	end
	return places
end

-- Whether the lane is empty round the place `along` it.
local function empty(lane, along)
	local x, y, z = game.lane_point(lane, along - ROOM)
	local to_x, to_y, to_z = game.lane_point(lane, along + ROOM)
	return game.cast_ray(x, y + 0.8, z, to_x - x, to_y - y, to_z - z) == nil
end

-- One of the kinds of car, each as often as its share.
local function any_of(kinds, all)
	local pick = game.random() * all
	for _, one in ipairs(kinds) do
		if pick <= one.up_to then
			return one.id
		end
	end
	return kinds[#kinds].id
end

-- Puts a car on a lane out of every player's sight, and gives what was
-- made: nil when none of the places it tried will do.
local function put_out(self, kinds, all, near, far)
	local places = middles(self)
	for try = 1, TRIES do
		local at = places[game.random(#places)]
		local turn = game.random() * 2 * math.pi
		local away = near + game.random() * (far - near)
		local up = if try % 2 == 0 then HEIGHTS[game.random(#HEIGHTS)] else 0
		local lane, along =
			game.lane_at(at[1] + math.cos(turn) * away, at[2] + up, at[3] + math.sin(turn) * away, nil, nil, nil, 45, "cars")
		if lane then
			local x, y, z, dx, _, dz = game.lane_point(lane, along)
			if nearest(places, x, z) >= near and empty(lane, along) then
				local kind = any_of(kinds, all)
				-- The turn about up that points -z, the way cars face, down
				-- the lane.
				local half = math.atan2(-dx, -dz) / 2
				local copy = game.spawn_xyz(kind, x, y + 0.6, z, 0, math.sin(half), 0, math.cos(half))
				local speed = game.setting(self, "speed")
				if speed > 0 then
					game.set_velocity_xyz(copy, dx * speed, 0, dz * speed)
				end
				return { kind = kind, x = x, y = y + 0.6, z = z }
			end
		end
	end
	return nil
end

function on_tick(self, dt)
	local key = "traffic " .. self
	local turn = (game.tick() + self) % game.setting(self, "every")
	local new = game.kept(key .. " new")
	if turn > 1 and not new then
		return
	end
	local near = game.setting(self, "near")
	local far = math.max(game.setting(self, "far"), near + 20)
	local cars = game.kept(key) or ""
	if turn == 1 then
		local kinds, all = cars_of(game.setting(self, "cars"))
		local share = math.clamp(share_at(game.setting(self, "hours"), game.lighting("clock_time")), 0, 1)
		if #kinds > 0 and count(cars) < math.floor(game.setting(self, "most") * share + 0.5) then
			local made = put_out(self, kinds, all, near, far)
			if made then
				game.keep(key .. " new", made)
			end
		end
		return
	end
	if new then
		cars ..= packed({ made_as(new) })
		game.keep(key .. " new", nil)
	end
	if turn == 0 then
		cars = look_after(cars, middles(self), far * 1.25)
	end
	game.keep(key, cars)
end
