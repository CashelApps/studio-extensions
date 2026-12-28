-- Keeps a weapon with its parts and finish on: as a new ready-made build, over
-- the one it was opened from or the weapon's own of that name, or as how the
-- weapon starts.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local book, wrong = common.book(kit)
	if not book then
		error(`{wrong.what} {wrong.fix}`, 0)
	end
	local build, off
	if util.given(arguments, "code") then
		local why
		build, why, off = Rules.read_code(book, util.given(arguments, "code") :: string)
		if not build then
			error(`That share code can't be read: {why}.`, 0)
		end
	else
		build, off = forms.read_build(book, arguments)
	end
	if not build then
		error("The kit has no weapon to build on.", 0)
	end
	local weapon = book.weapon[build.weapon]
	local as = arguments.as or "new"
	local more = {}
	for _, gone in off or {} do
		local part = book.part[gone.part]
		table.insert(more, `Left off {if part then part.name else gone.part}: {gone.why}`)
	end

	if as == "start" then
		local entry = common.need_entry(kit, "weapons", weapon.id)
		entry.starts = build.parts
		entry.finish = build.finish
		common.join(more, common.save(kit, { reason = `Change how {weapon.name} starts` }))
		return common.tell(arguments, common.say(`{weapon.name} starts like this now.`, more))
	end

	local id = util.given(arguments, "b_id")
	local name = util.given(arguments, "b_name")
	local entry
	if as == "keep" and name then
		for _, one in kit.builds do
			if one.weapon == build.weapon and string.lower(one.name or one.id) == string.lower(name) then
				entry = one
			end
		end
	end
	local over = entry ~= nil or as == "update"
	if entry then
		entry.name = name
	elseif as == "update" then
		if not id then
			error("Open a ready-made build first, or keep this as a new one.", 0)
		end
		entry = common.need_entry(kit, "builds", id)
		entry.name = name or entry.name
	else
		if not name then
			error("Give the build a name first.", 0)
		end
		entry = { id = common.new_id(kit, "builds", name), name = name }
		table.insert(kit.builds, entry)
	end
	if type(arguments.b_about) == "string" then
		entry.about = util.given(arguments, "b_about")
	end
	entry.weapon, entry.parts, entry.finish = build.weapon, build.parts, build.finish
	common.join(more, common.save(kit, { reason = `Keep the {entry.name} build` }))
	return common.tell(
		arguments,
		common.say(`{entry.name} is {if over then "saved" else "a ready-made build now"}. Its share code is {Rules.code(book, build)}.`, more),
		{ b_name = "", b_about = "" }
	)
end
