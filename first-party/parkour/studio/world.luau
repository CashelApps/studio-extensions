-- Reads the game's world for the reach map: the part of the scene to look
-- at, the lines and grapple points in it, and the map itself.
local kit = require("./shared")
local Reach = require("./reach")
local Moves = kit.Moves

local world = { Reach = Reach }
local sin, cos, rad, min, max, abs = math.sin, math.cos, math.rad, math.min, math.max, math.abs

-- One of an object's own directions in the world: it is turned about y,
-- then x, then z.
local function axis(rotation, which)
	local rx, ry, rz = rad(rotation[1] or 0), rad(rotation[2] or 0), rad(rotation[3] or 0)
	local x, y, z = if which == 1 then 1 else 0, if which == 2 then 1 else 0, if which == 3 then 1 else 0
	x, y = x * cos(rz) - y * sin(rz), x * sin(rz) + y * cos(rz)
	y, z = y * cos(rx) - z * sin(rx), y * sin(rx) + z * cos(rx)
	x, z = x * cos(ry) + z * sin(ry), -x * sin(ry) + z * cos(ry)
	return x, y, z
end

-- A zipline's or a rail's two ends, as the game works them out: `object`
-- has its `collider` field read.
function world.line(one, object)
	local settings, size = one.settings, object.scale or { 1, 1, 1 }
	local above = 0
	if object.kind == "model" and kit.solid_model(object) then
		-- The game measures what it is made of, wherever its origin is.
		local model, lowest = kit.model_size(one.id)
		if model then
			above = (lowest + model[2] / 2) * size[2]
			size = { model[1] * size[1], model[2] * size[2], model[3] * size[3] }
		end
	end
	local kind = kit.given(settings.kind) or "zipline"
	local which = ({ x = 1, y = 2, z = 3 })[settings.along or ""]
	if not which then
		which = if size[1] >= size[2] and size[1] >= size[3] then 1 elseif size[3] >= size[2] then 3 else 2
	end
	local long = tonumber(settings.length) or 0
	if long <= 0 then
		long = size[which] * (if object.kind == "capsule" and which == 2 then 2 else 1)
	end
	local dx, dy, dz = axis(object.rotation or { 0, 0, 0 }, which)
	local up = tonumber(settings.lift) or 0
	if kind == "rail" then
		up += min(size[1], size[2], size[3]) / 2
	end
	local mx, my, mz = axis(object.rotation or { 0, 0, 0 }, 2)
	local x, y, z = object.position[1] + mx * above, object.position[2] + my * above + up, object.position[3] + mz * above
	local half = long / 2
	return {
		id = one.id, name = one.name, kind = kind, one_way = settings.one_way == true,
		ax = x - dx * half, ay = y - dy * half, az = z - dz * half,
		bx = x + dx * half, by = y + dy * half, bz = z + dz * half,
	}
end

function world.lines(scene)
	local out = {}
	for _, one in kit.carriers(kit.LINE, 100) do
		if one.scene == scene then
			local object = kit.object(one.id, { "collider" })
			if object then
				table.insert(out, world.line(one, object))
			end
		end
	end
	return out
end

function world.hooks(scene)
	local out = {}
	for _, one in kit.carriers(kit.HOOK, 100) do
		if one.scene == scene then
			local object = kit.object(one.id)
			if object then
				table.insert(out, { id = one.id, name = one.name, x = object.position[1], y = object.position[2], z = object.position[3] })
			end
		end
	end
	return out
end

-- The square to look at round where it sets out from: as wide as what stands near
-- it, unless told.
local function area(args, start, s)
	local x, y, z = start[1], start[2], start[3]
	local x0, z0, x1, z1, top = x - 8 * s, z - 8 * s, x + 8 * s, z + 8 * s, y + 12 * s
	local near = 70 * s
	if type(args.at) == "table" and type(args.at[1]) == "number" then
		x, z = args.at[1], args.at[#args.at]
		x0, z0, x1, z1 = x, z, x, z
	end
	for _, one in kit.objects({ fields = { "body" }, limit = 200 }) do
		local body = one.fields and one.fields.body
		if body and body.text and body.text ~= "none" then
			local at, size = one.position, one.scale or { 1, 1, 1 }
			local hx, hz = min(size[1], 400) / 2, min(size[3], 400) / 2
			local dx, dz = abs(at[1] - x), abs(at[3] - z)
			if dx < near and dz < near then
				top = max(top, at[2] + size[2] / 2 + 3 * s)
				-- A wide ground under everything says nothing of where the
				-- level is.
				local ground = min(hx, hz) >= 20 * s and at[2] + size[2] / 2 <= y + 0.5 * s
				if hx < near and hz < near and not ground then
					x0, x1 = min(x0, at[1] - hx), max(x1, at[1] + hx)
					z0, z1 = min(z0, at[3] - hz), max(z1, at[3] + hz)
				end
			end
		end
	end
	local wide = tonumber(args.wide)
	if wide then
		wide = math.clamp(wide, 8 * s, 400 * s)
		return x - wide / 2, z - wide / 2, x + wide / 2, z + wide / 2, top
	end
	-- A little ground round it all, and no more than can be looked at well.
	local most = 110 * s
	local function fit(low, high, centre)
		low, high = low - 4 * s, high + 4 * s
		if high - low > most then
			low = math.clamp(centre - most / 2, low, high - most)
			high = low + most
		end
		return low, high
	end
	x0, x1 = fit(x0, x1, x)
	z0, z1 = fit(z0, z1, z)
	return x0, z0, x1, z1, top
end

-- Maps where the character of `input` can go, with the settings `with` in
-- place of its own when given. Answers the map, the character and its
-- numbers.
function world.map(input, with)
	local args = input.arguments or {}
	if kit.flat() then
		error("The map is for 3D games: this one is flat.", 0)
	end
	local object, walker = kit.character(input)
	local runner = object and kit.on(object.id, kit.RUNNER)
	if not runner then
		error(if object then `{object.name} has no parkour yet: give_parkour gives it the moves.`
			else "No character has parkour yet: give_parkour gives one the moves.", 0)
	end
	local scene = runner.scene or kit.scene_of(object)
	local me = kit.me(object, walker, scene)
	local settings = table.clone(runner.settings)
	for key, value in with or {} do
		settings[key] = value
	end
	local t = kit.tuned(object, walker, settings, me)
	local r = Moves.reaches(t)
	local s = me.tall / 1.8
	local start = { object.position[1], object.position[2], object.position[3] }
	start[2] -= select(2, kit.size(object))
	-- Or on top of another object.
	local from = kit.given(args.start) and kit.object(args.start)
	if from then
		start = { from.position[1], from.position[2] + (from.scale and from.scale[2] or 0) / 2, from.position[3] }
	elseif kit.given(args.start) then
		error(`The game has no object {args.start} to set out from.`, 0)
	end
	local x0, z0, x1, z1, top = area(args, start, s)
	local walk = walker and walker.settings or {}

	-- Rays go through the characters themselves.
	local through = {}
	for _, one in kit.carriers(kit.WALK, 24) do
		if one.scene == scene then
			table.insert(through, one.id)
		end
	end
	local function cast(x, y, z, dx, dy, dz, reach, skip)
		local past = through
		if skip then
			past = table.clone(through)
			table.move(skip, 1, #skip, #past + 1, past)
		end
		local hit = studio.cast_ray({
			from = { x = x, y = y, z = z },
			toward = { x = dx, y = dy, z = dz },
			reach = reach,
			scene = scene,
			skip = if #past > 0 then past else nil,
		})
		if not hit.hit then
			return nil
		end
		local p, n = hit.point, hit.normal
		return hit.object, p.x, p.y, p.z, n.x, n.y, n.z, hit.distance
	end
	local ask = {
		x0 = x0, z0 = z0, x1 = x1, z1 = z1, top = top, floor = start[2] - 60 * s,
		cell = max(0.55 * s, max(x1 - x0, z1 - z0) / 44),
		step = tonumber(walk.step_height) or 0.3,
		slope = cos(rad(tonumber(walk.max_slope) or 45)),
		tall = me.tall, start = start, rays = 8600,
		lines = world.lines(scene), hooks = world.hooks(scene),
	}
	local map = Reach.map({ cast = cast }, t, r, ask)
	if not map.start then
		error(`{if from then from.name else object.name} is over nothing to stand on, so there is nowhere to go from. Move it onto the ground first.`, 0)
	end
	map.from = from
	map.scene, map.object, map.me, map.settings = scene, object, me, settings
	return map
end

return world
