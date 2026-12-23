-- Adds a slot to the kit, or renames one: a place on a weapon that takes a
-- part, such as a sight, a core or a string.

local common = require("../common")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local name = util.given(arguments, "name")
	if not name then
		error("Give the slot a name. Nothing changed.", 0)
	end
	local id = util.given(arguments, "id")
	local slot
	if id then
		slot = common.need_entry(kit, "slots", id)
		slot.name = name
	else
		if common.find(kit, "slots", name) then
			error(`The kit has a slot called {name} already. Nothing changed.`, 0)
		end
		slot = { id = common.new_id(kit, "slots", name), name = name }
		table.insert(kit.slots, slot)
	end
	-- A new slot is no use until a weapon has it, so those asked for take it.
	local on = {}
	for _, word in util.words(arguments.weapons) or {} do
		local weapon = common.need_entry(kit, "weapons", word)
		weapon.slots = weapon.slots or {}
		if not util.has(weapon.slots, slot.id) then
			table.insert(weapon.slots, slot.id)
			table.insert(on, weapon.name)
		end
	end
	local says = common.save(kit, { reason = `{if id then "Rename" else "Add"} the {name} slot` })
	local words = if id then `The slot is called {name} now.`
		elseif #on > 0 then `{util.join(on)} {if #on == 1 then "has" else "have"} a {name} slot now.`
		else `The kit has a {name} slot. Turn it on for a weapon on the Weapons page.`
	return common.tell(arguments, "parts", common.say(words, says), { s_name = "" })
end
