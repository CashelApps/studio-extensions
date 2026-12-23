-- What the part on the Parts page does to a weapon with the changes in its
-- fields, beside the same weapon without it. It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read()
	if not kit or #kit.weapons == 0 then
		return { ready = false, why = "Add a weapon to see what a part does to it." }
	end
	local book = Rules.open(kit)
	local saved = common.find(kit, "parts", forms.chosen(arguments.p_id)) or {}
	local ok, part = pcall(forms.read_part, kit, saved, arguments)
	if not ok then
		return { ready = false, why = string.gsub(tostring(part), " Nothing changed%.$", "") }
	end
	for id, change in part.changes or {} do
		local read, why = Rules.read_change(id, change)
		if not read then
			return { ready = false, why = `{Rules.STAT[id] and Rules.STAT[id].name or id}: {why}.` }
		end
	end

	-- On the weapon the person picked, or the first it is made for.
	local weapon = book.weapon[forms.chosen(arguments.p_try) or ""]
	if not weapon or not Rules.made_for(weapon, part) then
		weapon = nil
		for _, one in book.weapons do
			if not weapon and Rules.made_for(one, part) then
				weapon = one
			end
		end
	end
	if not weapon then
		return { ready = false, why = "It is made for no weapon in the kit." }
	end
	local before = Rules.base(weapon)
	-- That weapon with nothing but this part on it.
	local bare, alone = table.clone(weapon), table.clone(part)
	bare.slots, bare.id, alone.id = { part.slot }, "it", "it"
	alone.fits, alone.needs, alone.blocks, alone.adds = nil, nil, nil, nil
	local pair = Rules.open({ weapons = { bare }, parts = { alone }, slots = { { id = part.slot, name = "Slot" } } })
	local after = Rules.stats(pair, { weapon = "it", parts = { [part.slot] = "it" } })
	local out = rating.of(book, after, before)
	out.weapon = weapon.name
	out.chips = {}
	for _, chip in Rules.chips(part, before) do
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
