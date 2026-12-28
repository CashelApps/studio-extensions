-- The rows of the workshop's lists to pick from, as a person opens or types
-- in one: the kit's weapons, parts, slots and finishes, the words a part can
-- be made for, need or keep off, the game's objects and materials, and the
-- parts one slot of the weapon on the page takes. It changes nothing.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local trying = require("../trying")
local util = require("../util")

-- What one list answers with at most.
local MOST = 64

-- What a part does in a few words: "+1.5 zoom, -10% move speed".
local function does(part): string?
	local out = {}
	for _, chip in Rules.chips(part, nil) do
		if #out < 3 then
			table.insert(out, chip.text)
		end
	end
	return if #out > 0 then table.concat(out, ", ") elseif part.for_looks then "Only for looks" else nil
end

local function entries(list, detail)
	local out = {}
	for _, entry in list do
		table.insert(out, { value = entry.id, label = entry.name or entry.id, detail = detail and detail(entry) })
	end
	return out
end

local LISTS = {
	weapons = function(kit)
		return entries(kit.weapons, function(weapon)
			return weapon.class
		end)
	end,
	parts = function(kit)
		return entries(kit.parts, does)
	end,
	slots = function(kit)
		return entries(kit.slots)
	end,
	finishes = function(kit)
		return entries(kit.finishes)
	end,
	fits = forms.fits,
	needs = forms.needs,
	blocks = forms.blocks,
	objects = function()
		local out = {}
		for _, object in game.objects() do
			table.insert(out, { value = object.id, label = object.name, detail = object.id })
		end
		return out
	end,
	materials = function()
		local out = {}
		for _, id in game.materials() do
			table.insert(out, { value = id, label = id })
		end
		return out
	end,
	slot_parts = function(kit, arguments)
		-- As the page has the weapon now, so each row offers what its name says.
		local now = trying.weapon(kit, arguments)
		local slot = now and now.rows and now.rows[tonumber(arguments.row) or 1]
		return if slot then entries(Rules.parts_for(now.book, now.book.weapon[now.saved.id], slot), does) else {}
	end,
}

-- How well `row` answers `find`: 1 starts with it, 2 has a word that does,
-- 3 holds it somewhere, nil doesn't.
local function rank(row, find: string): number?
	local label = string.lower(row.label)
	if string.sub(label, 1, #find) == find then
		return 1
	elseif string.find(" " .. label, " " .. find, 1, true) then
		return 2
	elseif string.find(`{label} {row.value} {string.lower(row.detail or "")}`, find, 1, true) then
		return 3
	end
	return nil
end

function run(input)
	local arguments = input.arguments or {}
	local list = LISTS[arguments.list or "parts"]
	if not list then
		error(`There is no list called {arguments.list}.`, 0)
	end
	local kit = common.read() or common.blank(nil)
	local find = string.lower(util.given(arguments, "search") or "")
	local rows = {}
	if type(arguments.none) == "string" and find == "" then
		table.insert(rows, { value = forms.NONE, label = arguments.none })
	end
	local found = { {}, {}, {} }
	for _, row in list(kit, arguments) do
		local at = if find == "" then 1 else rank(row, find)
		if at then
			table.insert(found[at], row)
		end
	end
	for _, some in found do
		for _, row in some do
			if #rows < MOST then
				table.insert(rows, row)
			end
		end
	end
	return { rows = rows }
end
