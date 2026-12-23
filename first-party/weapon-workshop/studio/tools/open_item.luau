-- Opens one of the kit's weapons, parts, finishes or ready-made builds on its
-- page of the workshop: its values go into the page's fields.

local common = require("../common")
local forms = require("../forms")
local util = require("../util")

local LISTS = { weapon = "weapons", part = "parts", finish = "finishes", build = "builds" }

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local kind = arguments.kind or "weapon"
	local list = LISTS[kind]
	if not list then
		error("Open a weapon, a part, a finish or a build. Nothing changed.", 0)
	end
	local entry = common.need_entry(kit, list, util.given(arguments, "id"))
	local shown
	if kind == "weapon" then
		shown = forms.weapon(kit, entry.id)
	elseif kind == "part" then
		shown = forms.part(kit, entry.id)
	elseif kind == "finish" then
		shown = forms.finish(kit, entry.id)
	else
		local book, wrong = common.book(kit)
		if not book then
			error(`{wrong.what} {wrong.fix} Nothing changed.`, 0)
		end
		shown = forms.build(kit, book, entry.id)
	end
	shown.said, shown.said_page = "", ""
	util.show(shown)
	return { says = `{entry.name or entry.id} is open.`, page = if kind == "build" then "fitting" else list }
end
