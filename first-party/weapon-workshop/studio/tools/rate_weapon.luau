-- How the weapon on the Weapons page shoots with the numbers in its fields and
-- the parts it has on there, beside how it is saved, and which slots it has.
-- It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")
local trying = require("../trying")
local util = require("../util")

-- The page's rows for parts: which of them this weapon has, and their names.
local function slots(now)
	local rows, open, of = {}, {}, {}
	if now and now.build then
		for _, slot in Rules.open_slots(now.book, now.build) do
			open[slot.id] = true
		end
		of = now.rows
	end
	for row = 1, forms.SLOTS do
		local slot = of[row]
		rows["s" .. row] = {
			shown = slot ~= nil and open[slot] == true,
			name = if slot then now.book.slot[slot].name else "Slot",
		}
	end
	return rows
end

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read() or common.blank(nil)
	local book = Rules.open(kit)
	local now, why = trying.weapon(kit, arguments)
	if not now then
		local none = rating.none(why)
		none.unsaved, none.settled, none.slots, none.has_slots = false, false, slots(nil), false
		none.off, none.any_off = "", false
		return none
	end
	local saved = now.saved
	local out = rating.of(book, now.stats, now.before, arguments.w_far)
	-- Whether the fields hold anything the kit doesn't yet, both read alike.
	out.unsaved = false
	if saved then
		out.unsaved = not util.same(forms.read_weapon(kit, saved, forms.weapon(kit, saved.id)), now.weapon)
			or not util.same(Rules.start(book, saved.id).parts, now.build.parts)
	end
	out.settled = not out.unsaved
	out.slots = slots(now)
	out.has_slots = false
	for _, row in out.slots do
		out.has_slots = out.has_slots or row.shown
	end
	local said = {}
	for _, gone in now.off do
		local part = book.part[gone.part]
		table.insert(said, `{if part then part.name else tostring(gone.part)} can't go on: {gone.why}.`)
	end
	out.off, out.any_off = table.concat(said, " "), #said > 0
	return out
end
