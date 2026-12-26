-- Make a town: gives the game's houses and shops people who live and work
-- in them, or changes the ones they have. Each has a home, a job, a name
-- and a day of their own. Everything is one change.

local game = require("./cashel/game")
local names = require("./core/names")
local settle = require("./core/settle")
local town = require("./core/town")

local function some(n, one, many)
	return string.format("%d %s", n, if n == 1 then one else many)
end

function run(input)
	local args = input.arguments or {}
	local why = game.no_town()
	if why then
		error(why, 0)
	end
	if args.rhythm and town.rhythm(args.rhythm) == nil then
		error("`rhythm` is one of " .. table.concat(town.names(), ", ") .. ".", 0)
	end
	local crowds = game.crowds()
	local looks
	for _, id in ipairs(args.looks or {}) do
		if game.object(id) == nil then
			error("There is no object `" .. tostring(id) .. "` for them to look like.", 0)
		end
		looks = looks or {}
		table.insert(looks, { id = id, share = 1 })
	end
	local kept = game.shown()
	local function word(given, key)
		return if given ~= nil and given ~= "" then given else kept[key]
	end
	local ask = {
		people = args.people or kept.town_people or 200,
		rhythm = word(args.rhythm, "town_rhythm"),
		names = word(args.names, "town_names") or names.LISTS[1].id,
		words = {
			home = word(args.homes, "town_homes"),
			work = word(args.work, "town_work"),
			out = word(args.out, "town_out"),
			eat = word(args.food, "town_food"),
		},
		leave = word(args.leave_out, "town_leave_out"),
		looks = looks,
		style = args.style,
		palette = args.palette,
		minutes = args.day_minutes,
	}
	local made = settle.make(game, ask, crowds, "Living Crowds gives the town its people")
	game.show({
		town_people = ask.people,
		town_rhythm = ask.rhythm,
		town_names = ask.names,
		town_homes = ask.words.home,
		town_work = ask.words.work,
		town_out = ask.words.out,
		town_food = ask.words.eat,
		town_leave_out = ask.leave,
	})

	local places = made.places
	local parts = { string.format("%s live in %s", some(ask.people, "person", "people"), some(#places.home, "home", "homes")) }
	if #places.work > 0 then
		table.insert(parts, "work at " .. some(#places.work, "place", "places"))
	end
	if #places.out > 0 then
		table.insert(parts, "go out to " .. some(#places.out, "place", "places"))
	end
	if #places.eat > 0 then
		table.insert(parts, "eat at " .. some(#places.eat, "place", "places"))
	end
	local says = table.concat(parts, ", ")
	says = string.gsub(says, ", ([^,]*)$", " and %1") .. "."
	if made.clock then
		says ..= string.format(" A day takes %g minutes of play.", made.minutes)
	else
		says ..= " This game has no World object to keep the time on, so their day takes 24 hours of play until it has a sky."
	end
	if made.drawn > 0 then
		says ..= string.format(" The game had nobody for them to look like, so it also has %d people made of plain shapes: swap them for your own.", made.drawn)
	end
	return { says = says, people = ask.people, homes = #places.home, groups = #made.groups }
end
