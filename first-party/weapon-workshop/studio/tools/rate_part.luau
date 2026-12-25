-- What the part on the Parts page does to a weapon with the changes in its
-- fields, beside the same weapon without it. It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")
local trying = require("../trying")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read()
	if not kit or #kit.weapons == 0 then
		return { ready = false, why = "Add a weapon to see what a part does to it." }
	end
	local book = Rules.open(kit)
	local now, why = trying.part(kit, book, arguments)
	if not now then
		return { ready = false, why = why }
	end
	local saved, part = now.saved, now.part
	local out = rating.of(book, now.stats, now.before, arguments.p_far)
	out.weapon = now.weapon.name
	out.chips = {}
	for _, chip in Rules.chips(part, now.before) do
		table.insert(out.chips, {
			text = chip.text,
			color = if chip.helps > 0 then "green" elseif chip.helps < 0 then "red" else "gray",
		})
	end
	out.chip_count = #out.chips
	out.no_chips = #out.chips == 0
	local kept = if saved.id then forms.read_part(kit, saved, forms.part(kit, saved.id)) else part
	out.unsaved = not util.same(kept, part)
	out.settled = not out.unsaved
	return out
end
