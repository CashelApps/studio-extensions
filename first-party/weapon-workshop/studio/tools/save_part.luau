-- Saves the Parts page's fields to the part they are of, or as a new part
-- when they are of none yet. A new one asked for by name starts from its
-- name, its slot and its look alone, whatever part the page has open.

local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	if arguments.as == "new" then
		arguments = {
			take_parts = arguments.take_parts, p_name = arguments.p_name, p_slot = arguments.p_slot,
			p_object = arguments.p_object, p_fits = arguments.p_fits,
		}
	end
	local id = util.given(arguments, "p_id")
	local part, at
	if id then
		part, at = common.need_entry(kit, "parts", id)
	else
		local name = util.given(arguments, "p_name")
		if not name then
			error("Give the new part a name first. Nothing changed.", 0)
		end
		part = {
			id = common.new_id(kit, "parts", name),
			number = common.next_number(kit, "parts"),
			name = name,
			slot = forms.chosen(arguments.p_slot) or (kit.slots[1] and kit.slots[1].id),
		}
		at = #kit.parts + 1
	end
	local after = forms.read_part(kit, part, arguments)
	kit.parts[at] = after

	local edits = {}
	local object = after.look and after.look.object
	if object then
		local found = game.object(object)
		if not found then
			error(`The game has no object called {object} for {after.name} to look like. Pick another, or leave it empty. Nothing changed.`, 0)
		end
		-- The weapon hangs copies of it, so it has to be a template that knows
		-- it is a part.
		if not game.behaviour_of(found, common.KINDS.part) then
			common.join(edits, common.behave(found, common.KINDS.part, "workshop", nil))
			common.take(arguments, common.CORE)
		end
		if found.template == false and not found.parent then
			table.insert(edits, common.set(object, "template", true))
		end
	end
	local says = common.save(kit, { edits = edits, reason = `{if id then "Change" else "Add"} {after.name}` })
	return common.tell(
		arguments,
		"parts",
		common.say(`{after.name} is {if id then "saved" else "in the kit"}.`, says),
		forms.part(kit, after.id)
	)
end
