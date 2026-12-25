-- Read town: what the Town life page shows, read afresh whenever the game
-- or the page's own fields change. It changes nothing.

local game = require("./cashel/game")
local say = require("./core/say")
local settle = require("./core/settle")
local town = require("./core/town")

local WHAT = { home = "Home", work = "Work", out = "To go", eat = "To eat" }

-- The first few places by name: "Mill, Forge and 3 more".
local function named(places, none)
	if #places == 0 then
		return none
	end
	local list = {}
	for i = 1, math.min(#places, 4) do
		table.insert(list, places[i].name)
	end
	local words = table.concat(list, ", ")
	if #places > #list then
		words ..= string.format(" and %d more", #places - #list)
	end
	return words
end

function run(input)
	local args = input.arguments or {}
	local why = game.no_town()
	local places = if why then { home = {}, work = {}, out = {}, eat = {} } else settle.places(game, {
		home = args.town_homes,
		work = args.town_work,
		out = args.town_out,
		eat = args.town_food,
	}, args.town_leave_out)
	local now = game.town()
	local world = game.world()
	local people = args.town_people or 200
	local groups = settle.groups(places, people, args.town_rhythm)
	local findings = if why then { { level = "info", title = "A town needs a 3D game", words = why } } else town.check(people, {
		home = #places.home,
		work = #places.work,
		out = #places.out,
		eat = #places.eat,
	}, world)
	local first = findings[1]
	local more = {}
	for i = 2, #findings do
		table.insert(more, findings[i].title .. ". " .. findings[i].words)
	end

	local rows = {}
	for _, role in ipairs({ "home", "work", "out", "eat" }) do
		for i, place in ipairs(places[role]) do
			if i <= 60 then
				table.insert(rows, { id = place.id, name = place.name, what = WHAT[role] })
			end
		end
	end
	local keeps = {}
	for _, group in ipairs(groups) do
		table.insert(keeps, { who = group.label, people = tostring(group.people), day = town.words(group.day) })
	end
	local rhythm = town.rhythm(args.town_rhythm) or town.RHYTHMS[1]
	return {
		some = now ~= nil,
		none = now == nil,
		ready = #places.home > 0,
		headline = if now then string.format("%s in this town.", if now.people == 1 then "1 person lives" else say.count(now.people) .. " people live") else "Nobody lives in this town yet.",
		press = if now then "Change the town" else "Bring the town to life",
		homes = named(places.home, "None found"),
		homes_count = #places.home,
		work = named(places.work, "None found"),
		work_count = #places.work,
		out = named(places.out, "None found"),
		out_count = #places.out,
		food = named(places.eat, "None found"),
		food_count = #places.eat,
		places = rows,
		groups = keeps,
		rhythm = rhythm.about,
		day = town.hours(groups),
		finding = first and { status = first.level, title = first.title, words = first.words },
		more = table.concat(more, " "),
		some_more = #more > 0,
		day_takes = if world.day == nil then "No clock"
			elseif world.day == 0 then "The clock stands still until the town is made"
			else string.format("%g minutes of play", world.day),
	}
end
