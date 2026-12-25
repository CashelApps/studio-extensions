-- The turn-weapon tool: turns a Weapon's sharp side round the way it points,
-- so another side of it leads the blow. The model itself stays as it is.
local Common = require("./common")
local Armoury = require("./armoury")
local Weapons = require("game/weapons")

local cos, sin = math.cos, math.sin

-- `p` turned by `a` round the line through `at` along the unit way `k`.
local function turned(p, at, k, a)
	local v = { p[1] - at[1], p[2] - at[2], p[3] - at[3] }
	local along = (v[1] * k[1] + v[2] * k[2] + v[3] * k[3]) * (1 - cos(a))
	local c = { k[2] * v[3] - k[3] * v[2], k[3] * v[1] - k[1] * v[3], k[1] * v[2] - k[2] * v[1] }
	local out = {}
	for i = 1, 3 do
		local value = at[i] + v[i] * cos(a) + c[i] * sin(a) + k[i] * along
		value = math.floor(value * 10000 + 0.5) / 10000
		-- Never -0, which reads oddly in a form.
		out[i] = if value == 0 then 0 else value
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	local weapon = Armoury.need(Armoury.meant(input))
	local values = weapon.values
	local by = tonumber(args.by) or 90
	if not Common.outline().deep then
		-- On a picture there are only the two sides.
		by = 180
	end
	local lie = Weapons.lie(values)
	if lie.from == nil then
		error(`{weapon.name} has no sharp edge marked yet. fit_weapon finds it, or set Edge starts and Edge ends.`, 0)
	end
	local a = math.rad(by)
	studio.edit_data_assets({
		edits = {
			{
				asset = weapon.id,
				values = { edge_from = turned(values.edge_from, lie.grip, lie.ahead, a), edge_to = turned(values.edge_to, lie.grip, lie.ahead, a) },
			},
		},
	})
	return { weapon = weapon.id, says = `{weapon.name}'s sharp side is turned {Common.Core.plain(by)} degrees round its length.` }
end
