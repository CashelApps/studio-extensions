-- What the window's forms say and nobody has saved yet, for everything that
-- shows the book as it would be: the window's own words beside its fields,
-- and the live views, which play it.
local Forms = require("./forms")
local Rules = require("game/rules")
local util = require("./util")

local Unsaved = {}

-- The panels that keep the window's values. The abilities' page keeps its
-- own, under names no other panel has.
local BOOK, ABILITIES = "book", "abilities"
Unsaved.PANELS = { BOOK, ABILITIES }

--- Which of the panels keeps a value.
function Unsaved.panel_of(key: string): string
	return if string.match(key, "^ability_") or string.match(key, "^buff_") then ABILITIES else BOOK
end

--- Every value of both panels as one table.
function Unsaved.panels()
	local all = {}
	for _, part in Unsaved.PANELS do
		for key, value in studio.read_panel({ part = part }) or {} do
			if Unsaved.panel_of(key) == part then
				all[key] = value
			end
		end
	end
	return all
end

--- Whether a section's form is open.
function Unsaved.is_open(panel, section: string): boolean
	return util.given(panel[`{Forms.PREFIX[section]}_title`]) ~= nil
end

--- The book as it would be with the open forms saved, or nil when that is
--- as it is, the id of the entry each open form is on, by section, and what
--- each form says, as the book takes it.
function Unsaved.book(panel, given)
	local with = table.clone(given)
	local open, entries = {}, {}
	for section in Forms.PREFIX do
		if section == "levels" then
			if Unsaved.is_open(panel, "levels") then
				with.levels = Forms.read(panel, "levels")
			end
		elseif Unsaved.is_open(panel, section) then
			local entry = Forms.read(panel, section)
			for name, value in entry do
				if type(value) == "table" and next(value) == nil then
					entry[name] = nil
				end
			end
			if entry.id and entry.id ~= "" then
				open[section], entries[section] = entry.id, entry
			end
		end
	end
	local function put(list, entry)
		local out, there = {}, false
		for _, one in list or {} do
			local same = type(one) == "table" and one.id == entry.id
			if same then
				there = true
				-- Its number, its place and its skills are not on the form.
				local merged = table.clone(entry)
				for _, name in { "n", "at", "skills" } do
					merged[name] = one[name]
				end
				table.insert(out, merged)
			else
				table.insert(out, one)
			end
		end
		if not there then
			table.insert(out, entry)
		end
		return out
	end
	for section, entry in entries do
		if section ~= "skills" then
			with[section] = put(with[section], entry)
		end
	end
	if entries.skills then
		local entry = table.clone(entries.skills)
		local on = entry.tree
		entry.tree = nil
		local trees = {}
		for _, tree in with.trees or {} do
			local copy = table.clone(tree)
			if type(tree) == "table" and tree.id == on then
				copy.skills = put(tree.skills, entry)
			end
			table.insert(trees, copy)
		end
		with.trees = trees
	end
	local wrote = {}
	for section, entry in entries do
		wrote[section] = { entry }
	end
	if with.levels ~= given.levels then
		wrote.levels = with.levels
	end
	return if next(wrote) ~= nil then Rules.read(with) else nil, open, wrote
end

--- A hero to try an ability on: of a class that can come to know it, at the
--- level it opens at or a little on. Answers the hero and its class.
function Unsaved.user_of(B, ability)
	local taught = {}
	for _, skill in B.skills do
		for _, give in skill.gives do
			if give.ability == ability.id and give.change == "" then
				taught[skill.tree] = skill.id
			end
		end
	end
	local found, skill = nil, nil
	for _, class in B.classes do
		if table.find(class.abilities, ability.id) then
			found, skill = class, nil
			break
		end
		for tree, id in taught do
			if not found and (#class.trees == 0 or table.find(class.trees, tree)) then
				found, skill = class, id
			end
		end
	end
	local level = math.min(B.levels.most, math.max(10, ability.needs_level))
	return { level = level, class = if found then found.id else nil, ranks = if skill then { [skill] = 1 } else {} }, found
end

return Unsaved
