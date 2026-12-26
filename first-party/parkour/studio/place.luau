-- Finds room in the level for something long and straight: a practice
-- course, or the set a move is shown in.
local kit = require("./shared")

local Place = {}

-- How far a strip can be looked along from `at`, the way `yaw` faces, before
-- anything stands in it, up to `long`. It is `left` and `right` across, to
-- each side of the line the runner keeps to. `shown` is what a ray goes
-- through (`kit.only_shown`).
local function clear_for(at, yaw, long, left, right, size, skip, shown)
	local turn = math.rad(yaw)
	local ax, az = -math.sin(turn), -math.cos(turn)
	local far = long
	for _, one in shown do
		if one.high > at[2] + 0.3 * size and one.low < at[2] + 6 * size then
			local near, past, first, last = math.huge, -math.huge, math.huge, -math.huge
			for _, corner in one.corners do
				local x, z = corner[1] - at[1], corner[2] - at[3]
				local along, aside = x * ax + z * az, z * ax - x * az
				near, past = math.min(near, along), math.max(past, along)
				first, last = math.min(first, aside), math.max(last, aside)
			end
			if past > 0 and near < far and last > -left and first < right then
				far = math.max(0, near)
				if far < 1 then
					return 0
				end
			end
		end
	end
	for _, up in { 1, 0.3, 2.2, 4, 6 } do
		for _, aside in { 0, -left, right, -0.5 * left, 0.5 * right } do
			local met = studio.cast_ray({
				from = { x = at[1] - az * aside, y = at[2] + up * size, z = at[3] + ax * aside },
				toward = { x = ax, y = 0, z = az },
				reach = far,
				skip = skip,
			})
			if met.hit then
				far = math.max(0, met.distance)
				if far < 1 then
					return 0
				end
			end
		end
	end
	return far
end

-- Which ways it is tried, from the character's own, and how far to its
-- side, in the order a person would look for it.
local WAYS = { 0, 90, -90, 180 }
local SIDES = { 0, 8, -8, 16, -16, 28, -28, 44, -44 }

-- The nearest place to `object` with room for it, or the roomiest: where
-- its start goes, the way it faces, how much of it is clear when that is
-- not all of it, and how far round to the side it is. `foot` is how far the
-- object's soles are under the place it is at. The strip is `wide` across, or
-- `wide` to its left and `right` to its right for one watched from there.
function Place.room(object, foot, yaw, long, wide, size, right)
	local left = if right then wide else 0.5 * wide
	right = right or left
	local best, place, turned, off = -1, nil, yaw, 0
	local shown = kit.only_shown(object, long + (4 + 44 + 8) * size)
	for _, side in SIDES do
		for _, way in WAYS do
			local turn = math.rad(yaw + way)
			local ax, az = -math.sin(turn), -math.cos(turn)
			local at = {
				object.position[1] + ax * 4 * size - az * side * size,
				object.position[2] - foot,
				object.position[3] + az * 4 * size + ax * side * size,
			}
			local far = clear_for(at, yaw + way, long, left, right, size, { object.id }, shown)
			if far > best + 1 then
				best, place, turned, off = far, at, yaw + way, math.max(math.abs(way), side ~= 0 and 45 or 0)
			end
			if far >= long then
				return place, turned, nil, off
			end
		end
	end
	return place, turned, best, off
end

-- A place `x` to the right, `y` up and `z` back from `at`, turned `yaw`
-- degrees, in the world.
function Place.at(at, yaw, x, y, z)
	local turn = math.rad(yaw)
	local c, s = math.cos(turn), math.sin(turn)
	return { at[1] + x * c + z * s, at[2] + y, at[3] - x * s + z * c }
end

return Place
