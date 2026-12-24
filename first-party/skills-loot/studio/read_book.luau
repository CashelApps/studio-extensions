-- Reads the game's book: what is in it and what is wrong with it, one
-- section, one entry with everything that uses it, or what a section's
-- fields mean.
local Begin = require("./begin")
local Change = require("./change")
local Forms = require("./forms")
local Heroes = require("./heroes")
local Rules = require("game/rules")
local Uses = require("./uses")
local Writing = require("./writing")
local util = require("./util")

local MOST = 60

-- How many of the things to put right are said in words; the rest are in
-- the answer's list.
local SAID = 5

-- What one field holds, as its row in the rules says it.
local function field_words(field)
	local kind = field[2]
	local out = { field = field[1], holds = kind, about = field.about }
	if kind == "choice" then
		if type(field[4]) == "string" then
			-- These say what each of them does.
			out.one_of = {}
			for _, row in Rules[field[4]] do
				table.insert(out.one_of, `{row[1]}: {row[2]}`)
			end
		else
			out.one_of = Rules.options_of(field[4])
		end
		out.left_out = field[3]
	elseif kind == "ref" or kind == "refs" or kind == "amounts" then
		out.of = field[4]
	elseif kind == "gives" or kind == "drops" then
		out.each = {}
		for _, row in Rules.rows_of(kind) do
			table.insert(out.each, field_words(row))
		end
	elseif kind == "number" or kind == "whole" then
		out.left_out = field[3]
		if field[4] and math.abs(field[4]) < 1e9 then
			out.least = field[4]
		end
		if field[5] and math.abs(field[5]) < 1e9 then
			out.most = field[5]
		end
	elseif kind ~= "id" and field[3] ~= "" then
		out.left_out = field[3]
	end
	return out
end

local function fields_of(section: string)
	local out = {}
	for _, field in if section == "levels" then Rules.LEVELS else Writing.SECTIONS[section].fields do
		-- Its number and its place among the skills are the plugin's own.
		if field[1] ~= "n" and field[1] ~= "skills" then
			table.insert(out, field_words(field))
		end
	end
	if section == "skills" then
		table.insert(out, 2, { field = "tree", holds = "ref", of = "trees", about = "The skill tree it stands on." })
	end
	return out
end

-- The entries of a section as the book has them, skills each with its tree.
local function entries_of(given, section: string)
	local out = {}
	if section == "skills" then
		for _, tree in given.trees or {} do
			for _, skill in (type(tree) == "table" and tree.skills) or {} do
				if type(skill) == "table" then
					table.insert(out, util.with(skill, { tree = tree.id }))
				end
			end
		end
		return out
	end
	for _, entry in given[section] or {} do
		if type(entry) == "table" then
			local copy = util.with(entry, nil)
			if section == "trees" then
				local ids = {}
				for _, skill in entry.skills or {} do
					table.insert(ids, skill.id)
				end
				copy.skills = ids
			end
			table.insert(out, copy)
		end
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	local book = Begin.open()
	if args.fields then
		if not util.given(args.section) then
			error("Say which section's fields to list.", 0)
		end
		return { section = args.section, fields = fields_of(args.section) }
	end
	if not book then
		if args.heroes then
			return { heroes = {}, some = false }
		end
		return { says = "This game has no book yet. `start` begins one, whole or empty, and gives the player what a hero needs.", has_book = false }
	end
	local given = book:given()
	local B = Rules.read(given)
	if args.heroes then
		local heroes = Heroes.all(B)
		for _, hero in heroes do
			hero.picture = Forms.picture(if hero.player then "hero" elseif hero.levels then "skull" else "box")
			hero.what = if hero.player then "Player" elseif hero.levels then "Character" else "Loot"
			hero.growth = if hero.levels then `{if hero.class_name ~= "" then `{hero.class_name}, ` else ""}level {hero.level}{if hero.tough ~= 100 then `, {hero.tough}% health` else ""}` else ""
			hero.gives = if hero.loot ~= "" then `{hero.loot_name}, {if hero.when == "beaten" then "when beaten" elseif hero.when == "opened" then "when opened" elseif hero.when == "touched" then "when touched" else "when asked"}` else ""
		end
		return { heroes = heroes, some = #heroes > 0 }
	end

	if util.given(args.section) then
		local section = args.section
		if section == "levels" then
			return { section = "levels", levels = given.levels or {}, as_played = B.levels }
		end
		local entries, wanted = entries_of(given, section), string.lower(args.search or "")
		local found, left = {}, 0
		for _, entry in entries do
			local fits = if util.given(args.id) then entry.id == args.id else string.find(string.lower(`{entry.id} {entry.name or ""}`), wanted, 1, true) ~= nil
			if fits then
				if #found < MOST then
					table.insert(found, entry)
				else
					left += 1
				end
			end
		end
		if util.given(args.id) then
			local entry = found[1]
			if not entry then
				error(`The book has no {Writing.SECTIONS[section].one} called {args.id}.`, 0)
			end
			local wrong = {}
			for _, problem in B.problems do
				if problem.section == section and problem.id == args.id then
					table.insert(wrong, Change.said_of(problem))
				end
			end
			local gives = B.by[section][args.id] and B.by[section][args.id].gives
			return {
				section = section,
				entry = entry,
				used_by = Uses.of(B, section, args.id),
				gives = if gives then Rules.gives_lines(B, gives, 1) else nil,
				problems = wrong,
			}
		end
		return {
			section = section,
			entries = found,
			says = if left > 0 then `{left} more: search for them by name, or ask for one by its id.` elseif #entries == 0 then `The book has no {section} yet.` else nil,
		}
	end

	local counts, problems = {}, {}
	for _, section in Rules.SECTIONS do
		counts[section.name] = #B[section.name]
	end
	counts.skills = #B.skills
	for i = 1, math.min(#B.problems, 30) do
		table.insert(problems, Change.said_of(B.problems[i]))
	end
	local names = { "level" }
	for _, stat in B.stats do
		table.insert(names, stat.id)
	end
	local says = "Nothing in the book needs putting right."
	if #problems > 0 then
		local named = table.concat(problems, " ", 1, math.min(#problems, SAID))
		local left = #B.problems - SAID
		says = `{util.count(#B.problems, "thing")} in the book {if #B.problems == 1 then "needs" else "need"} putting right. {named}{if left > 0 then ` And {left} more.` else ""}`
	end
	return {
		has_book = true,
		counts = counts,
		formulas_may_name = names,
		bars = Rules.bars(B),
		problems = problems,
		says = says,
	}
end
