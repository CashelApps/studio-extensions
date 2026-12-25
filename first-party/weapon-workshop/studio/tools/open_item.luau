-- Opens one of the kit's weapons, parts or finishes on its page of the
-- workshop: its values go into the page's fields. A ready-made build, or a
-- player's share code, goes on its weapon there.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local util = require("../util")

local LISTS = { weapon = "weapons", part = "parts", finish = "finishes", build = "builds" }

-- Puts `shown` on the page, or stops: a page that kept another one's numbers
-- under this one's name would save them over it.
local function open(shown, name: string)
	local why = util.show(shown)
	if why then
		error(`{name} can't be opened: {why}`, 0)
	end
end

-- The Weapons page with a ready-made build on, the build a share code stands
-- for, or a weapon as it starts.
local function on_weapon(arguments, kit)
	local book, wrong = common.book(kit)
	if not book then
		error(`{wrong.what} {wrong.fix}`, 0)
	end
	local id, code = util.given(arguments, "id"), util.given(arguments, "code")
	local build, says
	if id then
		local entry = common.need_entry(kit, "builds", id)
		build = Rules.settle(book, entry)
		says = `{entry.name or entry.id} is on {book.weapon[build.weapon].name}. Save to start it like this.`
	elseif code then
		local why, off
		build, why, off = Rules.read_code(book, code)
		if not build then
			error(`That share code can't be read: {why}.`, 0)
		end
		local left = {}
		for _, gone in off or {} do
			local part = book.part[gone.part]
			table.insert(left, `Left off {if part then part.name else gone.part}: {gone.why}`)
		end
		says = common.say(`That code is on {book.weapon[build.weapon].name}.`, left)
	else
		local weapon = common.need_entry(kit, "weapons", util.given(arguments, "weapon"))
		build = Rules.start(book, weapon.id)
		says = `{weapon.name} is on the page as it starts.`
	end
	local shown = forms.weapon(kit, build.weapon)
	for key, value in forms.slots(kit, book, build) do
		shown[key] = value
	end
	shown.w_finish = forms.pick(kit, "finishes", build.finish, "As it is made")
	open(shown, book.weapon[build.weapon].name)
	return { says = says, page = "weapons" }
end

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local kind = arguments.kind or "weapon"
	local list = LISTS[kind]
	if not list then
		error("Open a weapon, a part, a finish or a build.", 0)
	end
	if kind == "build" then
		return on_weapon(arguments, kit)
	end
	local entry = common.need_entry(kit, list, util.given(arguments, "id"))
	local shown
	if kind == "weapon" then
		shown = forms.weapon(kit, entry.id)
	elseif kind == "part" then
		shown = forms.part(kit, entry.id)
	else
		shown = forms.finish(kit, entry.id)
	end
	open(shown, entry.name or entry.id)
	-- No words: the page shows what it opened, and a notice for each row
	-- picked would only be in the way.
	return { opened = entry.name or entry.id, page = list }
end
