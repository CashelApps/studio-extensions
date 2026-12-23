-- Where each part sits on a weapon: the sums, and nothing of any engine.
--
-- A weapon's own space has x to its right, y up and its muzzle along -z,
-- in metres, with the weapon object's own place at 0, 0, 0. A turn is
-- three angles in degrees, about x, then y, then z, as three.js, Unity's
-- transform inspector and this kit write one. An engine whose front is
-- another way turns the whole answer once, in the part that uses it.

local Mounts = {}

local rad = math.pi / 180

--- The turn `{ x, y, z, w }` of three angles in degrees.
function Mounts.turn(degrees)
	local x, y, z = (degrees and degrees[1] or 0) * rad / 2, (degrees and degrees[2] or 0) * rad / 2, (degrees and degrees[3] or 0) * rad / 2
	if x == 0 and y == 0 and z == 0 then
		return { 0, 0, 0, 1 }
	end
	local c1, c2, c3 = math.cos(x), math.cos(y), math.cos(z)
	local s1, s2, s3 = math.sin(x), math.sin(y), math.sin(z)
	return {
		s1 * c2 * c3 + c1 * s2 * s3,
		c1 * s2 * c3 - s1 * c2 * s3,
		c1 * c2 * s3 + s1 * s2 * c3,
		c1 * c2 * c3 - s1 * s2 * s3,
	}
end

--- One turn after another: `outer`, then `inner` in its space.
function Mounts.both(outer, inner)
	local ax, ay, az, aw = outer[1], outer[2], outer[3], outer[4]
	local bx, by, bz, bw = inner[1], inner[2], inner[3], inner[4]
	return {
		aw * bx + ax * bw + ay * bz - az * by,
		aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw,
		aw * bw - ax * bx - ay * by - az * bz,
	}
end

--- The point `at` turned by `turn`.
function Mounts.turned(turn, at)
	local qx, qy, qz, qw = turn[1], turn[2], turn[3], turn[4]
	local x, y, z = at[1], at[2], at[3]
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return {
		x + qw * tx + qy * tz - qz * ty,
		y + qw * ty + qz * tx - qx * tz,
		z + qw * tz + qx * ty - qy * tx,
	}
end

-- A mount as the kit writes one, `{ at, turn, size }`, as a place.
local function place(mount)
	local at = mount and mount.at
	return {
		at = { at and at[1] or 0, at and at[2] or 0, at and at[3] or 0 },
		turn = Mounts.turn(mount and mount.turn),
		size = mount and mount.size or 1,
	}
end

--- `inner`, a place in `outer`'s space, in the space `outer` is in.
function Mounts.within(outer, inner)
	local at = Mounts.turned(outer.turn, inner.at)
	return {
		at = {
			outer.at[1] + at[1] * outer.size,
			outer.at[2] + at[2] * outer.size,
			outer.at[3] + at[3] * outer.size,
		},
		turn = Mounts.both(outer.turn, inner.turn),
		size = outer.size * inner.size,
	}
end

--- The other way round: where `at`, a place in the space `outer` is in, is in
--- `outer`'s own space.
function Mounts.inside(outer, at)
	local back = { -outer.turn[1], -outer.turn[2], -outer.turn[3], outer.turn[4] }
	local from = Mounts.turned(back, { at.at[1] - outer.at[1], at.at[2] - outer.at[2], at.at[3] - outer.at[3] })
	local size = if outer.size ~= 0 then outer.size else 1
	return {
		at = { from[1] / size, from[2] / size, from[3] / size },
		turn = Mounts.both(back, at.turn),
		size = at.size / size,
	}
end

--- Where the part in `slot` of a build goes on its weapon: `{ at, turn,
--- size, point }`, or nil when nothing says. `point` is the name of a point
--- of the weapon's own model the rest is measured from, or nil for the
--- weapon's own place. A slot another part brings is placed on that part,
--- which carries it wherever it goes itself.
function Mounts.of(book, build, slot, depth)
	depth = depth or 0
	local weapon = book.weapon[build.weapon]
	if not weapon or depth > 8 then
		return nil
	end
	local own = weapon.mounts and weapon.mounts[slot]
	local out
	if own then
		out = place(own)
		out.point = own.point
	else
		for holding, id in build.parts do
			local part = book.part[id]
			local mount = part and part.mounts and part.mounts[slot]
			if mount and holding ~= slot then
				local under = Mounts.of(book, build, holding, depth + 1)
				if under then
					out = Mounts.within(under, place(mount))
					out.point = under.point
					break
				end
			end
		end
	end
	return out
end

--- The same, with the part's own object set as its look says: a model
--- whose middle is off, that faces another way or is drawn at another size.
function Mounts.part(book, build, slot)
	local part = book.part[build.parts[slot] or ""]
	local on = Mounts.of(book, build, slot)
	if not on or not part then
		return on
	end
	local out = Mounts.within(on, place(part.look))
	out.point = on.point
	return out
end

--- The mount `slot` needs for its part to be at `at`, a place on the weapon,
--- and what holds that mount: the weapon, or the part that brings the slot.
--- Nil when nothing gives the slot a place to begin with.
function Mounts.to_be_at(book, build, slot, at)
	local weapon = book.weapon[build.weapon]
	local part = book.part[build.parts[slot] or ""]
	if not weapon or not part then
		return nil, nil
	end
	-- The part's look sits in its mount, so the mount is where the part is
	-- with that taken away.
	local look = place(part.look)
	local turn = Mounts.both(at.turn, { -look.turn[1], -look.turn[2], -look.turn[3], look.turn[4] })
	local size = at.size / (if look.size ~= 0 then look.size else 1)
	local off = Mounts.turned(turn, look.at)
	local mount = { at = { at.at[1] - off[1] * size, at.at[2] - off[2] * size, at.at[3] - off[3] * size }, turn = turn, size = size }
	if weapon.mounts and weapon.mounts[slot] then
		return mount, weapon
	end
	for holding, id in build.parts do
		local holder = book.part[id]
		if holding ~= slot and holder and holder.mounts and holder.mounts[slot] then
			local under = Mounts.of(book, build, holding, 0)
			if under then
				return Mounts.inside(under, mount), holder
			end
		end
	end
	return mount, weapon
end

--- A turn as three angles in degrees, about x, then y, then z.
function Mounts.degrees(turn)
	local x, y, z, w = turn[1], turn[2], turn[3], turn[4]
	local m13 = 2 * (x * z + w * y)
	local about_y = math.asin(math.max(-1, math.min(1, m13)))
	local about_x, about_z
	if math.abs(m13) < 0.9999999 then
		about_x = math.atan2(2 * (w * x - y * z), 1 - 2 * (x * x + y * y))
		about_z = math.atan2(2 * (w * z - x * y), 1 - 2 * (y * y + z * z))
	else
		about_x = math.atan2(2 * (y * z + w * x), 1 - 2 * (x * x + z * z))
		about_z = 0
	end
	return { about_x / rad, about_y / rad, about_z / rad }
end

return Mounts
