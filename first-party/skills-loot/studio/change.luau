-- Changing the game's book, shared by the window and `write_book`: the
-- entries go in, and everything that follows from them goes with them in
-- the same change: an object for each new item and effect, a place in the
-- game's state for each new stat, and the screens, which carry the book's
-- names and pictures.
local Begin = require("./begin")
local Things = require("./things")
local Rules = require("game/rules")
local Writing = require("./writing")
local Write = require("./screens/write")
local game = require("./game")
local util = require("./util")

local Change = {}

--- The sections in the order they are written, so whatever names another
--- comes after it.
Change.SECTIONS = { "levels", "stats", "classes", "trees", "skills", "abilities", "buffs", "rarities", "affixes", "items", "loot" }

--- The game's book, or a plain refusal when it has none.
function Change.open()
	local book = Begin.open()
	if not book then
		error("This game has no book yet. Set the game up first.", 0)
	end
	return book
end

local function said_of(problem): string
	local field = if problem.field ~= "" then ` {problem.field}` else ""
	return `{problem.section}{if problem.id ~= "" then ` {problem.id}` else ""}{field} {problem.says}`
end
Change.said_of = said_of

--- The first of the game's players that is a hero.
function Change.hero()
	for _, object in game.players() do
		if game.behaviour_of(object, Things.LEVELS) then
			return object
		end
	end
	return nil
end

--- Puts entries in the book: `entries[section]` is a list of them (one
--- table for `levels`), and `removes[section]` a list of ids. Answers how
--- many were new, changed and taken out.
function Change.write(book, entries, removes)
	local new, changed, gone = 0, 0, 0
	for _, section in Change.SECTIONS do
		for _, id in (removes and removes[section]) or {} do
			if not Writing.SECTIONS[section] or section == "levels" then
				error(`Nothing can be taken out of {section}. Nothing changed.`, 0)
			end
			if not book:remove(section, id) then
				error(`The book has no {Writing.SECTIONS[section].one} called {tostring(id)}. Nothing changed.`, 0)
			end
			gone += 1
		end
	end
	for _, section in Change.SECTIONS do
		local given = entries[section]
		if section == "levels" then
			if given then
				book:write("levels", given)
				changed += 1
			end
		else
			for _, entry in given or {} do
				if book:write(section, entry) then
					new += 1
				else
					changed += 1
				end
			end
		end
	end
	return new, changed, gone
end

--- Puts the changed book in the game, with what follows from it. `before`
--- is what was wrong with the book as it was. Answers what it made, the
--- screens it wrote and left, and what is newly wrong.
function Change.finish(book, before, how)
	local B = Rules.read(book:given())
	local edits = {}
	for _, edit in book:edits() do
		table.insert(edits, edit)
	end
	if #edits == 0 and not how.makes then
		return { B = B, made = {}, wrote = {}, left = {}, wrong = {}, same = true }
	end
	-- What a tool made for the book is under one object, so a game without
	-- it was never set up and gets only the book.
	local made = {}
	if game.object(Things.HOME) then
		made = Begin.things(edits, B, how.makes)
	end
	if game.declares("stats") or game.object(Things.HOME) then
		Begin.stats(edits, B)
		-- A book that began empty has its first stat only now.
		for _, object in game.objects() do
			if game.behaviour_of(object, Things.LEVELS) then
				Things.keep_stats(edits, B, object)
			end
		end
	end
	local wrote, left = {}, {}
	local hero = Change.hero()
	local last = Write.last()
	if hero and last then
		wrote, left = Write.edits(edits, B, hero, last)
	end
	studio.apply_game_edits({ edits = edits, reason = how.reason })
	local known = {}
	for _, problem in before or {} do
		known[said_of(problem)] = true
	end
	local wrong = {}
	for _, problem in B.problems do
		if not known[said_of(problem)] then
			table.insert(wrong, said_of(problem))
		end
	end
	return { B = B, made = made, wrote = wrote, left = left, wrong = wrong }
end

--- What to say of screens left as somebody made them, or nil for none.
function Change.left(left: { string }): string?
	local one = #left == 1
	return if #left == 0 then nil else `{util.count(#left, "screen")} somebody changed by hand {if one then "was" else "were"} left alone; add_screens writes {if one then "it" else "them"} again with redo.`
end

--- What `Change.finish` did beside the book, in words.
function Change.words(done): { string }
	local says = {}
	if #done.made > 0 then
		table.insert(says, `Made {util.count(#done.made, "object")} for new items and effects: {util.listed(done.made)}.`)
	end
	table.insert(says, Change.left(done.left))
	if #done.wrong > 0 then
		local some = {}
		for i = 1, math.min(#done.wrong, 6) do
			table.insert(some, done.wrong[i])
		end
		table.insert(says, `To put right: {table.concat(some, "; ")}{if #done.wrong > 6 then `; and {#done.wrong - 6} more` else ""}.`)
	end
	return says
end

return Change
