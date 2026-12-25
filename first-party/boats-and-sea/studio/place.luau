-- Where a boat can lie: open water deep enough for her, clear of land, of
-- jetties and of other boats, as near as there is to a place. It looks
-- with the Studio's own rays at the game as it stands and changes nothing.

local kit = require("./shared")
local Hulls = require("game/hulls")

local place = {}

-- What a berth must have for design `d`: how much water she draws and how
-- much room she takes, in metres.
function place.needs(d)
	local middle = Hulls.facts(d, 0).middle
	return {
		draws = math.max(d.depth / 2 + middle, 0.1) + d.keel,
		long = d.length, wide = d.beam, high = d.depth / 2 - middle + 1,
	}
end

-- Whether a place lies on `water`, at least `room` metres in from its edge.
-- An ocean has none.
function place.on(water, x, z, room)
	if water.kind == "ocean" then
		return true
	end
	local a = math.rad(water.turn)
	local dx, dz = x - water.x, z - water.z
	return math.abs(dx * math.cos(a) - dz * math.sin(a)) + room <= water.half_x and math.abs(dx * math.sin(a) + dz * math.cos(a)) + room <= water.half_z
end

-- The water at a place: the smallest one there, so a pool on a ship at sea
-- is the pool.
function place.water(waters, x, z)
	local best, least = nil, math.huge
	for _, water in waters do
		local size = if water.kind == "ocean" then 1e30 else water.half_x * water.half_z
		if place.on(water, x, z, 0) and size < least then
			best, least = water, size
		end
	end
	return best
end

-- Whether a place on `water` is deep enough for `needs` with nothing in the
-- way over it.
function place.deep(water, x, z, needs, skip)
	local scene, level = water.scene, water.level
	local top = needs.high + 1
	local hit = studio.cast_ray({
		from = { x = x, y = level + top, z = z }, toward = { x = 0, y = -1, z = 0 }, reach = top + needs.draws + 0.4, scene = scene, skip = skip,
	})
	return not hit.hit
end

-- Whether she can lie at a place pointing along `heading`: her middle, her
-- ends and her sides all over deep clear water. The answer's second word
-- says what is wrong.
function place.fits(water, x, z, heading, needs, others, skip)
	local a = math.rad(heading)
	local dx, dz = math.sin(a), -math.cos(a)
	local long, wide = needs.long * 0.55 + 0.5, needs.wide * 0.55 + 0.5
	if not place.on(water, x, z, math.max(long, wide)) then
		return false, "is too near the water's edge"
	end
	for _, other in others do
		if (other.x - x) ^ 2 + (other.z - z) ^ 2 < ((other.long + needs.long) * 0.5 + 1.5) ^ 2 then
			return false, `is on top of {other.name}`
		end
	end
	for _, at in { { 0, 0 }, { long, 0 }, { -long, 0 }, { 0, wide }, { 0, -wide } } do
		if not place.deep(water, x + dx * at[1] - dz * at[2], z + dz * at[1] + dx * at[2], needs, skip) then
			return false, "is over land or too shallow for her"
		end
	end
	return true, nil
end

-- The way she should point at a berth: away from `from_x, from_z` first,
-- with the longest clear run ahead of her.
local function facing(water, x, z, from_x, from_z, needs, skip)
	local dx, dz = x - from_x, z - from_z
	local out = if dx * dx + dz * dz > 1 then math.deg(math.atan2(dx, -dz)) % 360 else 0
	local best, open = out, -1
	local run = needs.long * 6
	for _, off in { 0, 45, -45, 90, -90, 180 } do
		local a = math.rad(out + off)
		local hit = studio.cast_ray({
			from = { x = x, y = water.level + 0.4, z = z }, toward = { x = math.sin(a), y = 0, z = -math.cos(a) }, reach = run, scene = water.scene, skip = skip,
		})
		local room = if hit.hit then hit.distance or 0 else run
		if room >= run then
			return (out + off) % 360
		elseif room > open then
			best, open = (out + off) % 360, room
		end
	end
	return best
end

-- The widest of `waters` in `scene`, or in any with none given: an ocean
-- before a lake. Nil when there is none.
function place.widest(waters, scene)
	local best = nil
	for _, water in waters do
		if scene and water.scene and water.scene ~= scene then
			continue
		elseif not best or (water.kind == "ocean" and best.kind ~= "ocean") then
			best = water
		elseif (water.kind == "ocean") == (best.kind == "ocean") and water.half_x * water.half_z > best.half_x * best.half_z then
			best = water
		end
	end
	return best
end

-- The boats already on the water, as places to keep clear of. A template
-- is never there.
function place.boats(skip_id)
	local out = {}
	local templates = kit.templates()
	for _, object in kit.query({ 'vehicle = "boat"' }, { "collider_size" }) do
		if object.id ~= skip_id and not templates[object.id] then
			local size = object.fields.collider_size
			local v = size and (size.vector3 or size.vector)
			table.insert(out, { id = object.id, name = object.name, scene = object.parent.kind == "scene" and object.parent.id or nil, x = object.position[1], y = object.position[2], z = object.position[3], long = if v then math.max(v[1], v[3]) else math.max(object.scale[1], object.scale[3]) })
		end
	end
	return out
end

-- Where the game's player starts, or nil.
function place.start()
	local found = kit.query({ "player" }, {})[1]
	return found and { x = found.position[1], y = found.position[2], z = found.position[3], high = math.abs(found.scale[2]), id = found.id, name = found.name } or nil
end

-- The nearest berth to (x, z) on any of `waters` for a boat of `needs`:
-- { water, x, z, heading, away } or nil. It looks in rings that widen, all
-- round, out to about a mile, at `most` places.
function place.berth(waters, x, z, needs, others, skip, most)
	local tried = 0
	local ring = 0
	while ring <= 1800 and tried < (most or 420) do
		local round = if ring == 0 then 1 else 12
		for i = 0, round - 1 do
			-- Each ring starts a little further round, so they don't line up.
			local a = i / round * math.pi * 2 + ring
			local px, pz = x + math.sin(a) * ring, z - math.cos(a) * ring
			local water = place.water(waters, px, pz)
			if water then
				local heading = if ring > 1 then math.deg(a) % 360 else 0
				tried += 1
				if place.fits(water, px, pz, heading, needs, others, skip) then
					return { water = water, x = px, z = pz, heading = facing(water, px, pz, x, z, needs, skip), away = ring }
				end
			end
		end
		ring = if ring == 0 then math.max(needs.long * 0.8, 5) else ring * 1.3 + 1
	end
	return nil
end

-- Which way to look, in compass degrees, to see (x, z) from `far` metres off
-- with none of the `others` standing in between: `toward`, or as little
-- round from it as will do, by one of `turns` if only some will.
function place.sight(x, z, far, toward, others, turns)
	for _, turn in turns or { 0, 30, -30, 60, -60, 90, -90, 135, -135, 180 } do
		local a = math.rad(toward + turn)
		local back_x, back_z = -math.sin(a), math.cos(a)
		local clear = true
		for _, one in others do
			local dx, dz = one.x - x, one.z - z
			local along = dx * back_x + dz * back_z
			if along > 0 and along < far + one.long and math.abs(dx * back_z - dz * back_x) < one.long * 0.6 + along * 0.12 then
				clear = false
				break
			end
		end
		if clear then
			return (toward + turn) % 360
		end
	end
	return toward % 360
end

local SIDES = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
-- Where one place is from another, as a person says it.
function place.from(x, z, from_x, from_z, whom)
	local dx, dz = x - from_x, z - from_z
	local far = math.sqrt(dx * dx + dz * dz)
	if far < 1 then
		return if whom == "the middle of the game" then `right in {whom}` else `right where {whom} is`
	end
	local side = SIDES[math.floor(math.deg(math.atan2(dx, -dz)) % 360 / 45 + 0.5) % 8 + 1]
	return `{math.floor(far + 0.5)} m {side} of {whom}`
end

return place
