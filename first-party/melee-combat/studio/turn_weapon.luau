-- The turn-weapon tool: turns a Weapon's sharp side round the way it points,
-- so another side of it leads the blow. The model itself stays as it is.
local Common = require("./common")
local Armoury = require("./armoury")
local Weapons = require("game/weapons")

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
				values = {
					edge_from = Armoury.turned(values.edge_from, lie.grip, lie.ahead, a),
					edge_to = Armoury.turned(values.edge_to, lie.grip, lie.ahead, a),
				},
			},
		},
	})
	return { weapon = weapon.id, says = `{weapon.name}'s sharp side is turned {Common.Core.plain(by)} degrees round its length.` }
end
