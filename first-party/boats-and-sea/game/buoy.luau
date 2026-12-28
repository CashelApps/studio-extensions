-- The buoy behaviour: whatever wears it rides the waves where it stands, as
-- if on a mooring: a race mark, a channel marker, a pontoon, a crate for
-- looks. Give it no body, or a kinematic one; a thing that should drift and
-- be knocked about is a dynamic body, which the engine floats by itself.

local KIND = "cashel.boats_and_sea.buoy"
-- Spelt this way so the state stays the buoys' own (aboard.luau says why).
local put = game.set

function on_tick(self, _dt)
	local x, y, z = game.position_xyz(self)
	local here = game.water_at(x, y, z)
	if not here then
		return
	end
	if not game.get(self, "boats_buoy.began") then
		-- How it was placed on the water is how it stays on the waves.
		local qx, qy, qz, qw = game.rotation(self)
		put(self, "boats_buoy.began", true)
		put(self, "boats_buoy.yaw", math.atan2(2 * (qw * qy + qx * qz), 1 - 2 * (qy * qy + qx * qx)))
		put(self, "boats_buoy.lift", math.clamp(y - here, -100, 100))
	end
	game.set_position_xyz(self, x, here + game.get(self, "boats_buoy.lift"), z)

	local tips = game.setting(self, "tips", KIND)
	if tips <= 0 then
		return
	end
	local wide = game.setting(self, "across", KIND) / 2
	local east = game.water_at(x + wide, here, z) or here
	local south = game.water_at(x, here, z + wide) or here
	local nx, nz = -(east - here) / wide * tips, -(south - here) / wide * tips
	local long = math.sqrt(nx * nx + nz * nz + 1)
	-- The turn that takes straight up to the wave's own up, then the way it
	-- was turned when it was placed.
	local w = 1 + 1 / long
	local tx, tz = nz / long, -nx / long
	local yaw = game.get(self, "boats_buoy.yaw") / 2
	local s, c = math.sin(yaw), math.cos(yaw)
	game.set_rotation(self, tx * c - tz * s, w * s, tx * s + tz * c, w * c)
end
