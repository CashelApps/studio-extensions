-- The build on the Fitting room page: what each of its slots takes, what it
-- shoots like beside the weapon as it starts, and its share code. It changes
-- nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local rating = require("../rating")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.read()
	if not kit or #kit.weapons == 0 then
		return { ready = false, why = "Add a weapon first." }
	end
	local book = Rules.open(kit)
	local build, off = forms.read_build(book, arguments)
	local weapon = book.weapon[build.weapon]
	local start = Rules.start(book, weapon.id)
	local out = rating.of(book, Rules.stats(book, build), Rules.stats(book, start))
	out.weapon = weapon.name
	out.code = Rules.code(book, build)

	local open = {}
	for _, slot in Rules.open_slots(book, build) do
		open[slot.id] = true
	end
	out.slots = {}
	local slots = Rules.every_slot(book, weapon)
	for row = 1, forms.SLOTS do
		local slot = slots[row]
		local options = { { value = forms.NONE, label = "Empty" } }
		if slot then
			for _, part in Rules.parts_for(book, weapon, slot) do
				local chips = {}
				for _, chip in Rules.chips(part, nil) do
					table.insert(chips, chip.text)
				end
				table.insert(options, { value = part.id, label = part.name, description = table.concat(chips, ", ", 1, math.min(#chips, 4)) })
			end
		end
		out.slots["s" .. row] = {
			shown = slot ~= nil and open[slot] == true,
			name = if slot then book.slot[slot].name else "Slot",
			options = options,
		}
	end
	local said = {}
	for _, entry in off or {} do
		local part = book.part[entry.part]
		table.insert(said, `{if part then part.name else tostring(entry.part)} came off: {entry.why}.`)
	end
	out.off = table.concat(said, " ")
	out.any_off = #said > 0
	return out
end
