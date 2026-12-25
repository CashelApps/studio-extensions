-- How the weapon on the Weapons page shoots with the numbers in its fields,
-- beside how it shoots now. It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")
local trying = require("../trying")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read() or common.blank(nil)
	local book = Rules.open(kit)
	local now, why = trying.weapon(kit, arguments)
	if not now then
		local none = rating.none(why)
		none.unsaved, none.settled = false, false
		return none
	end
	local saved = now.saved
	local out = rating.of(book, now.stats, now.before, arguments.w_far)
	-- Whether the fields hold anything the kit doesn't yet, both read alike.
	out.unsaved = saved ~= nil and not util.same(forms.read_weapon(kit, saved, forms.weapon(kit, saved.id)), now.weapon)
	out.settled = not out.unsaved
	return out
end
