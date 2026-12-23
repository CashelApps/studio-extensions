-- Opens one of the kit's weapons, parts, finishes or ready-made builds on its
-- page of the workshop: its values go into the page's fields. The fitting room
-- also takes a weapon as it starts, and a player's share code.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local util = require("../util")

local LISTS = { weapon = "weapons", part = "parts", finish = "finishes", build = "builds" }

-- Puts up a weapon as it starts, or the build a share code stands for.
local function fitting(arguments, kit)
	local book, wrong = common.book(kit)
	if not book then
		error(`{wrong.what} {wrong.fix} Nothing changed.`, 0)
	end
	local code = util.given(arguments, "code")
	local build, says
	if code then
		local why, off
		build, why, off = Rules.read_code(book, code)
		if not build then
			error(`That share code can't be read: {why}. Nothing changed.`, 0)
		end
		says = {}
		for _, gone in off or {} do
			local part = book.part[gone.part]
			table.insert(says, `Left off {if part then part.name else gone.part}: {gone.why}`)
		end
		says = common.say(`That code is {book.weapon[build.weapon].name}. It is up now.`, says)
	else
		local weapon = common.need_entry(kit, "weapons", util.given(arguments, "weapon"))
		build = Rules.start(book, weapon.id)
	end
	local shown = forms.build(kit, book, nil, build)
	shown.b_code = ""
	shown.said, shown.said_page = says or "", if says then "fitting" else ""
	util.show(shown)
	return { says = says or `{book.weapon[build.weapon].name} is up as it starts.`, page = "fitting" }
end

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local kind = arguments.kind or "weapon"
	local list = LISTS[kind]
	if not list then
		error("Open a weapon, a part, a finish or a build. Nothing changed.", 0)
	end
	local id = util.given(arguments, "id")
	if kind == "build" and not id then
		return fitting(arguments, kit)
	end
	local entry = common.need_entry(kit, list, id)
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
