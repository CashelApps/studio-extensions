-- Marks on the ground, drawn for one frame from a script's `on_show`: lines
-- that follow the terrain, a block's edge and the front it will stand on.
-- Any game's script can draw with them.
local Marks = {}

local atan2, ceil, cos, max, sin, sqrt = math.atan2, math.ceil, math.cos, math.max, math.sin, math.sqrt

local LIFT, THICK = 0.12, 0.09
-- How far above and below its floor a mark looks for the terrain.
local REACH = 200

export type Ground = { land: { number }?, floor: number }

-- The ground the marks are laid on: `land` is the terrain's object plus one,
-- as `commander.land` keeps it, or 0 for none, and `floor` is the height to
-- use where there is no terrain.
function Marks.ground(land: number, floor: number): Ground
	return { land = if land > 0 and game.exists(land - 1) then { land - 1 } else nil, floor = floor }
end

local function height(x: number, z: number, ground: Ground): number
	if ground.land then
		-- `on_show` can't ask for the terrain's height, but it can cast a ray
		-- that sees the terrain and nothing else.
		local met, _, y = game.cast_ray(x, ground.floor + REACH, z, 0, -2 * REACH, 0, ground.land, true)
		if met then
			return y
		end
	end
	return ground.floor
end

-- A line on the ground from one place to another, in `pieces` straight
-- parts, each laid on the terrain.
function Marks.line(ax: number, az: number, bx: number, bz: number, ground: Ground, pieces: number, wide: number, r: number, g: number, b: number)
	local lx, lz = ax, az
	local ly = height(ax, az, ground)
	for i = 1, pieces do
		local t = i / pieces
		local x, z = ax + (bx - ax) * t, az + (bz - az) * t
		local y = height(x, z, ground)
		local dx, dy, dz = x - lx, y - ly, z - lz
		local flat = sqrt(dx * dx + dz * dz)
		if flat > 0.01 then
			local turn, tilt = atan2(-dz, dx) / 2, atan2(dy, flat) / 2
			local s, c, u, v = sin(turn), cos(turn), sin(tilt), cos(tilt)
			game.show_piece(
				"box",
				(x + lx) / 2, (y + ly) / 2 + LIFT, (z + lz) / 2,
				s * u, s * v, c * u, c * v,
				sqrt(flat * flat + dy * dy) + wide, THICK, wide,
				r, g, b
			)
		end
		lx, ly, lz = x, y, z
	end
end

-- The edge of a block standing at (x, z) and facing (fx, fz), `hw` to each
-- side and `hd` before and behind, with an arrow on its front.
function Marks.block(x: number, z: number, ground: Ground, fx: number, fz: number, hw: number, hd: number, fine: boolean, r: number, g: number, b: number)
	local rx, rz = -fz, fx
	local across = if fine then max(1, ceil(hw / 8)) else 1
	local deep = if fine then max(1, ceil(hd / 8)) else 1
	local ax, az = x + fx * hd - rx * hw, z + fz * hd - rz * hw
	local bx, bz = x + fx * hd + rx * hw, z + fz * hd + rz * hw
	Marks.line(ax, az, bx, bz, ground, across, 0.35, r, g, b)
	if not fine then
		return
	end
	local cx, cz = x - fx * hd + rx * hw, z - fz * hd + rz * hw
	local dx, dz = x - fx * hd - rx * hw, z - fz * hd - rz * hw
	Marks.line(bx, bz, cx, cz, ground, deep, 0.18, r, g, b)
	Marks.line(cx, cz, dx, dz, ground, across, 0.18, r, g, b)
	Marks.line(dx, dz, ax, az, ground, deep, 0.18, r, g, b)
	local tip = hd + 2.6
	Marks.line(x + fx * (hd + 0.8) - rx * 1.6, z + fz * (hd + 0.8) - rz * 1.6, x + fx * tip, z + fz * tip, ground, 1, 0.35, r, g, b)
	Marks.line(x + fx * (hd + 0.8) + rx * 1.6, z + fz * (hd + 0.8) + rz * 1.6, x + fx * tip, z + fz * tip, ground, 1, 0.35, r, g, b)
end

return Marks
