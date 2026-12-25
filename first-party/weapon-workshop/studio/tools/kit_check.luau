-- Runs by itself after each change the assistant makes: says when the weapon
-- kit no longer works, or the game and the kit no longer agree.

local checking = require("../checking")
local common = require("../common")

local MOST = 8

function run(_input)
	local kit, why = common.read()
	if why then
		return { findings = { {
			rule = "weapon_kit_unread",
			cause = `The weapon kit in modules/weapon-kit.luau can't be read: {why}`,
			suggestion = "Undo the change to it, or change the kit with the Weapon workshop's own tools.",
		} } }
	end
	local findings = {}
	if kit then
		for _, entry in checking.all(kit, 40) do
			-- What only looks odd is on the workshop's Weapons page.
			if entry.level == "stops" and #findings < MOST then
				table.insert(findings, { rule = "weapon_kit_" .. entry.rule, cause = entry.what, suggestion = entry.fix })
			end
		end
	end
	return { findings = findings }
end
