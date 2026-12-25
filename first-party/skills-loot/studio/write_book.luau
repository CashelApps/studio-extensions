-- Changes the game's book: entries of any of its sections put in, changed
-- and taken out, all in one change to undo. An entry names its `id` and
-- only the fields it changes; an empty list or word puts a field back to
-- what it is when left out. A game with no book gets one holding only this.
local Begin = require("./begin")
local Board = require("./board")
local Change = require("./change")
local Rules = require("game/rules")
local game = require("./game")
local util = require("./util")

-- What `makes` may say of a new item's object, and of a new effect's.
local ITEM = { "model", "colour", "use", "stack", "weight", "health", "restores", "restores_by", "gives" }
local EFFECT = { "lasts", "stat", "a_second", "scales", "by", "damage_type" }

local function only(how, names)
	local out, any = {}, false
	for _, name in names do
		if how[name] ~= nil then
			out[name], any = how[name], true
		end
	end
	return if any then out else nil
end

function run(input)
	local args = input.arguments or {}
	local book, _, begun = Begin.book("empty")
	local before = Rules.read(book:given()).problems
	local entries, any = {}, false
	for _, section in Change.SECTIONS do
		if args[section] ~= nil then
			entries[section], any = args[section], true
		end
	end
	if not any and next(args.remove or {}) == nil then
		error("Say what to write: a list of entries for a section, such as stats, or remove.", 0)
	end
	local new, changed, gone = Change.write(book, entries, args.remove)
	local there, makes = {}, { items = {}, effects = {} }
	for _, id in util.keys(args.makes) do
		if game.object(id) then
			table.insert(there, id)
		end
		makes.items[id] = only(args.makes[id], ITEM)
		makes.effects[id] = only(args.makes[id], EFFECT)
	end
	local done = Change.finish(book, before, { reason = "Skills and Loot changes the book", makes = makes })
	Board.again(done.B)
	local says = Change.words(done)
	if done.same then
		table.insert(says, 1, "Nothing in the book had changed.")
	else
		local parts = {}
		for _, row in { { new, "new" }, { changed, "changed" }, { gone, "taken out" } } do
			if row[1] > 0 then
				table.insert(parts, `{row[1]} {row[2]}`)
			end
		end
		table.insert(says, 1, `The book has {util.listed(parts)}.`)
		if begun then
			table.insert(says, 1, "Began the game's book.")
		end
	end
	if #there > 0 then
		table.insert(says, `{util.listed(there)} {if #there == 1 then "was" else "were"} in the game already, so {if #there == 1 then "its object is" else "their objects are"} as before.`)
	end
	local problems = {}
	for i = 1, math.min(#done.B.problems, 30) do
		table.insert(problems, Change.said_of(done.B.problems[i]))
	end
	return { says = table.concat(says, " "), new = new, changed = changed, taken_out = gone, made = done.made, problems = problems }
end
