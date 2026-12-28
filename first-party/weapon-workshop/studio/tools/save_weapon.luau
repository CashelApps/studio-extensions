-- Saves the Weapons page's fields to the weapon they are of, with the parts it
-- has on there as those it starts with.

local common = require("../common")
local forms = require("../forms")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local weapon, at = common.need_entry(kit, "weapons", util.given(arguments, "w_id"))
	local after = forms.read_weapon(kit, weapon, arguments)
	kit.weapons[at] = after

	-- What no longer fits comes off, rather than stopping the save over a slot
	-- that was just taken away.
	local off = {}
	local bare = util.copy(kit)
	bare.weapons[at].starts = {}
	local book = common.book(bare)
	if book then
		book.weapon[after.id].starts = after.starts
		local worn, gone = forms.worn(book, book.weapon[after.id], arguments)
		if after.starts or next(worn.parts) ~= nil then
			after.starts = worn.parts
		end
		off = gone or {}
	end

	local says = common.save(kit, { edits = common.follow_weapon(after, weapon.name), reason = `Change {after.name}` })
	local lost = {}
	for _, gone in off do
		table.insert(lost, common.find(kit, "parts", gone.part).name)
	end
	if #lost > 0 then
		table.insert(says, 1, `It no longer starts with {util.join(lost)}, which doesn't fit it now`)
	end
	return common.tell(arguments, common.say(`{after.name} is saved.`, says), forms.weapon(kit, after.id))
end
