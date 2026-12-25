-- Town place: says what one object is to the town, whatever it is called: a
-- home, a workplace, somewhere to go, somewhere to eat, or nothing at all.
-- A town that has its people already settles them again at once.

local game = require("./cashel/game")
local settle = require("./core/settle")
local town = require("./core/town")

local KEYS = { home = "town_homes", work = "town_work", out = "town_out", eat = "town_food", none = "town_leave_out" }
local CHOICES = {
	{ "home", "A home", "is a home now" },
	{ "work", "A place to work", "is a workplace now" },
	{ "out", "Somewhere to go", "is somewhere to go now" },
	{ "eat", "Somewhere to eat", "is somewhere to eat now" },
	{ "none", "Nothing: leave it out", "is left out of the town now" },
}

-- `text`, a list of words, with `id` in it or not.
local function with(text, id, has)
	local words = {}
	for _, word in ipairs(game.words(text)) do
		if word ~= string.lower(id) then
			table.insert(words, word)
		end
	end
	if has then
		table.insert(words, id)
	end
	return table.concat(words, ", ")
end

function run(input)
	local args = input.arguments or {}
	local why = game.no_town()
	if why then
		error(why, 0)
	end
	local id = args.object or (args.row and args.row.id) or game.handed(input)
	local object = id and id ~= "" and game.object(id)
	if not object then
		error("Choose an object in the scene first.", 0)
	end
	local as = args.as
	if as == nil then
		local choices = {}
		for _, choice in ipairs(CHOICES) do
			table.insert(choices, choice[2])
		end
		local answer = studio.ask_person({
			key = "as",
			question = "What is “" .. object.name .. "” to the people who live in the town?",
			choices = choices,
		})
		for _, choice in ipairs(CHOICES) do
			if choice[2] == answer then
				as = choice[1]
			end
		end
	end
	local said
	for _, choice in ipairs(CHOICES) do
		said = if choice[1] == as then choice[3] else said
	end
	if said == nil then
		error("`as` is one of home, work, out, eat, none.", 0)
	end

	local kept = game.shown()
	local values = {}
	for role, key in pairs(KEYS) do
		values[key] = with(kept[key] or settle.WORDS[role], id, role == as)
	end
	local says = "“" .. object.name .. "” " .. said .. "."
	local now = game.town()
	if now then
		settle.make(game, {
			people = now.people,
			rhythm = kept.town_rhythm,
			names = kept.town_names,
			words = { home = values.town_homes, work = values.town_work, out = values.town_out, eat = values.town_food },
			leave = values.town_leave_out,
		}, game.crowds(), "Living Crowds settles the town again")
	else
		says ..= " Bring the town to life under Town life."
	end
	game.show(values)
	return { says = says, page = "life" }
end
