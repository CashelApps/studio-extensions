-- How the weapon on the Weapons page shoots with the numbers in its fields,
-- beside how it shoots now. It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read() or common.blank(nil)
	local book = Rules.open(kit)
	local saved = common.find(kit, "weapons", forms.chosen(arguments.w_id))
	local ok, weapon = pcall(forms.read_weapon, kit, saved or {}, arguments)
	if not ok then
		return { ready = false, why = tostring(weapon) }
	end
	local stats = Rules.base(weapon)
	local out = rating.of(book, stats, if saved then Rules.base(saved) else stats)
	out.saved = saved ~= nil
	return out
end
