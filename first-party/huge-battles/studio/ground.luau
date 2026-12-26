-- The ground a battle is fought on, for the battles the Studio plays by
-- itself: high ground and slopes count in the game, so they count there too.
-- The whole field is read once, as heights a few metres apart.
local Ground = {}

-- How far apart the heights are at the least, how many are read at the most
-- (`check_terrain` takes 1,024 at a time), and how far past its regiments a
-- battle may spread, metres.
local STEP, MOST, ROUND = 10, 1000, 60

-- The sculpted grounds of a scene: where each stands, and all that says how
-- high it is.
local grounds = {}

local function of_scene(scene: string): { any }
	if grounds[scene] then
		return grounds[scene]
	end
	local out, cursor = {}, nil
	repeat
		local page = studio.query_objects({
			settings = { 'shape = "plane"', "height_map" }, under = scene, fields = { "height_map", "max_height", "min_height" },
			limit = 50, cursor = cursor,
		})
		for _, object in page.objects or {} do
			table.insert(out, object)
		end
		cursor = page.next
	until not cursor
	grounds[scene] = out
	return out
end

-- The scene a battle's ground is in: a new level's is that of the one it is
-- copied from.
local function scene_of(model): string?
	return if model.copy_of then model.copy_of.scene else model.scene
end

-- The game's own mark of what each of its assets holds.
local assets = nil

local function holds(asset): string
	if not assets then
		local ok, all = pcall(studio.read_game_json, { path = "game.json", part = "assets" })
		assets = if ok and type(all) == "table" then all else {}
	end
	local one = assets[tostring(asset)]
	return if type(one) == "table" then tostring(one.content) else ""
end

local function plain(value)
	if type(value) == "table" then
		local _, inside = next(value)
		return inside
	end
	return value
end

-- What the ground of a battle is, in words that change whenever it does:
-- nothing where it is flat.
function Ground.mark(model): string
	local scene = scene_of(model)
	if not model.three_d or not scene then
		return ""
	end
	local words = {}
	for _, one in of_scene(scene) do
		local fields = one.fields or {}
		local map = plain(fields.height_map)
		table.insert(words, string.format("%.2f %.2f %.2f %.2f %.2f %.2f %.2f %s %s %s", one.position[1], one.position[2], one.position[3],
			one.rotation[2], one.scale[1], one.scale[2], one.scale[3], tostring(plain(fields.max_height)), tostring(plain(fields.min_height)), holds(map)))
	end
	return table.concat(words, ";")
end

-- The heights under a battle and round it, or nil where it is flat: a table
-- of numbers that can be handed from one run to the next.
function Ground.read(model): any
	local scene = scene_of(model)
	if not model.three_d or not scene or #model.regiments == 0 or #of_scene(scene) == 0 then
		return nil
	end
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for _, r in model.regiments do
		x0, z0, x1, z1 = math.min(x0, r.x), math.min(z0, r.z), math.max(x1, r.x), math.max(z1, r.z)
	end
	x0, z0, x1, z1 = x0 - ROUND, z0 - ROUND, x1 + ROUND, z1 + ROUND
	local step = STEP
	local wide, deep
	repeat
		wide, deep = math.ceil((x1 - x0) / step) + 1, math.ceil((z1 - z0) / step) + 1
		step *= 1.1
	until wide * deep <= MOST
	step /= 1.1
	-- The highest ground at each place, as the game has it. Off every ground,
	-- it goes on as it is at the nearest one's edge.
	local high, edge = table.create(wide * deep, -math.huge), table.create(wide * deep, 0)
	for _, one in of_scene(scene) do
		local turn = math.rad(one.rotation[2])
		local c, s = math.cos(turn), math.sin(turn)
		local half_x, half_z = math.abs(one.scale[1]) / 2 - 0.01, math.abs(one.scale[3]) / 2 - 0.01
		local points, inside = table.create(wide * deep), table.create(wide * deep)
		for j = 0, deep - 1 do
			for i = 0, wide - 1 do
				local dx, dz = x0 + i * step - one.position[1], z0 + j * step - one.position[3]
				local u, v = c * dx - s * dz, s * dx + c * dz
				table.insert(inside, math.abs(u) <= half_x and math.abs(v) <= half_z)
				table.insert(points, { math.clamp(u, -half_x, half_x), math.clamp(v, -half_z, half_z) })
			end
		end
		local ok, said = pcall(studio.check_terrain, { terrain = one.id, heights_only = true, points = points })
		for n, place in if ok and type(said) == "table" then said.heights or {} else {} do
			if type(place.height) == "number" then
				local y = one.position[2] + place.height
				edge[n] = y
				high[n] = if inside[n] then math.max(high[n], y) else high[n]
			end
		end
	end
	local heights = table.create(wide * deep)
	for n = 1, wide * deep do
		-- To the decimetre: they are handed on as words.
		heights[n] = math.floor((if high[n] > -math.huge then high[n] else edge[n]) * 10 + 0.5)
	end
	return { x = x0, z = z0, step = step, wide = wide, deep = deep, heights = heights }
end

-- How high the ground is at a place, and how steep, degrees.
function Ground.at(ground, x: number, z: number): (number, number)
	local wide, heights, step = ground.wide, ground.heights, ground.step
	local u = math.clamp((x - ground.x) / step, 0, wide - 1.001)
	local v = math.clamp((z - ground.z) / step, 0, ground.deep - 1.001)
	local i, j = math.floor(u), math.floor(v)
	u, v = u - i, v - j
	local n = j * wide + i + 1
	local a, b, c, d = heights[n], heights[n + 1], heights[n + wide], heights[n + wide + 1]
	local near, far = a + (b - a) * u, c + (d - c) * u
	local left, right = a + (c - a) * v, b + (d - b) * v
	local along, across = (right - left) / step, (far - near) / step
	return (near + (far - near) * v) / 10, math.deg(math.atan(math.sqrt(along * along + across * across) / 10))
end

return Ground
