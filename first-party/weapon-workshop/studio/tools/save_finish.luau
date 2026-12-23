-- Saves the Finishes page's fields to the finish they are of, or as a new
-- finish when they are of none yet.

local common = require("../common")
local forms = require("../forms")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local id = util.given(arguments, "f_id")
	local finish, at
	if id then
		finish, at = common.need_entry(kit, "finishes", id)
	else
		local name = util.given(arguments, "f_name")
		if not name then
			error("Give the new finish a name first. Nothing changed.", 0)
		end
		finish = { id = common.new_id(kit, "finishes", name), number = common.next_number(kit, "finishes"), name = name }
		at = #kit.finishes + 1
	end
	local after = forms.read_finish(finish, arguments)
	kit.finishes[at] = after
	local says = common.save(kit, { reason = `{if id then "Change" else "Add"} the {after.name} finish` })
	return common.tell(
		arguments,
		"finishes",
		common.say(`The {after.name} finish is {if id then "saved" else "in the kit"}.`, says),
		forms.finish(kit, after.id)
	)
end
