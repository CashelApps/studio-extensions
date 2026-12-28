-- Where one thing is as another sees it, from the places and turns the
-- Studio gives in the world. A turn is written as the game writes it: three
-- angles in degrees, about y, then x, then z.

local pose = {}

local function quaternion(degrees)
	local x, y, z = math.rad(degrees[1]) / 2, math.rad(degrees[2]) / 2, math.rad(degrees[3]) / 2
	local cx, cy, cz, sx, sy, sz = math.cos(x), math.cos(y), math.cos(z), math.sin(x), math.sin(y), math.sin(z)
	return sx * cy * cz + cx * sy * sz, cx * sy * cz - sx * cy * sz, cx * cy * sz - sx * sy * cz, cx * cy * cz + sx * sy * sz
end

local function degrees(x, y, z, w)
	local up = 2 * (y * z - w * x)
	local pitch = math.asin(math.clamp(-up, -1, 1))
	if math.abs(up) > 0.99999 then
		-- Straight up or down, where turning and rolling are one.
		return { math.deg(pitch), math.deg(math.atan2(2 * (w * y - x * z), 1 - 2 * (y * y + z * z))), 0 }
	end
	return { math.deg(pitch), math.deg(math.atan2(2 * (x * z + w * y), 1 - 2 * (x * x + y * y))), math.deg(math.atan2(2 * (x * y + w * z), 1 - 2 * (x * x + z * z))) }
end

-- The position and turn that `thing` would have as a child of `holder`,
-- both of them `{ position, rotation }` in the world.
function pose.inside(holder, thing)
	local bx, by, bz, bw = quaternion(holder.rotation)
	bx, by, bz = -bx, -by, -bz
	local x, y, z = thing.position[1] - holder.position[1], thing.position[2] - holder.position[2], thing.position[3] - holder.position[3]
	local tx, ty, tz = 2 * (by * z - bz * y), 2 * (bz * x - bx * z), 2 * (bx * y - by * x)
	local at = { x + bw * tx + by * tz - bz * ty, y + bw * ty + bz * tx - bx * tz, z + bw * tz + bx * ty - by * tx }
	local ax, ay, az, aw = quaternion(thing.rotation)
	return at, degrees(
		bw * ax + bx * aw + by * az - bz * ay,
		bw * ay - bx * az + by * aw + bz * ax,
		bw * az + bx * ay - by * ax + bz * aw,
		bw * aw - bx * ax - by * ay - bz * az
	)
end

return pose
