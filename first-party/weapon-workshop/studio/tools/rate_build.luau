-- The build on the Fitting room page: which slots it has, what it shoots like
-- beside the weapon as it starts, and its share code. It changes
-- nothing.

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
		local none = rating.none("Add a weapon first.")
		none.weapon, none.title, none.code, none.off, none.any_off, none.slots = "", "", "", "", false, {}
		for row = 1, forms.SLOTS do
			none.slots["s" .. row] = { shown = false, name = "Slot" }
		end
		return none
	end
	local book = Rules.open(kit)
	local now = trying.build(book, arguments)
	local build, weapon = now.build, now.weapon
	local out = rating.of(book, now.stats, now.before, arguments.b_far)
	out.weapon = weapon.name
	-- What the page is headed: the ready-made build being looked at, or the
	-- weapon as it starts.
	out.title = util.given(arguments, "b_id") and util.given(arguments, "b_name") or weapon.name
	out.code = Rules.code(book, build)

	local open = {}
	for _, slot in Rules.open_slots(book, build) do
		open[slot.id] = true
	end
	out.slots = {}
	local slots = Rules.every_slot(book, weapon)
	for row = 1, forms.SLOTS do
		local slot = slots[row]
		out.slots["s" .. row] = {
			shown = slot ~= nil and open[slot] == true,
			name = if slot then book.slot[slot].name else "Slot",
		}
	end
	local said = {}
	for _, entry in now.off do
		local part = book.part[entry.part]
		table.insert(said, `{if part then part.name else tostring(entry.part)} came off: {entry.why}.`)
	end
	out.off = table.concat(said, " ")
	out.any_off = #said > 0
	return out
end
