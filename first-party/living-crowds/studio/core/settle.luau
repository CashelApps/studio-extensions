-- Settling a town: finds its homes, workplaces and places to go by what
-- they are called, shares its people out among them, and gives them their
-- days. What finds and writes them is handed in as `game`, so nothing here
-- knows which engine it is.

local names = require("./names")
local people = require("./people")
local town = require("./town")

local settle = {}

-- What the places of a town are usually called.
settle.WORDS = {
	home = "house, home, cottage, flat, apartment, cabin, hut, farmhouse",
	work = "shop, office, workshop, forge, smithy, mill, farm, factory, school, warehouse, dock",
	out = "square, park, pub, tavern, inn, church, fountain, bench, beach",
	eat = "stall, cafe, café, bakery, restaurant, diner, canteen, kitchen",
}
-- The order a place is claimed in, when its name says two things.
settle.ROLES = { "eat", "work", "out", "home" }

-- The most places of one kind a town uses, spread evenly over all it found.
local MOST_PLACES = 400

local function thinned(places)
	if #places <= MOST_PLACES then
		return places
	end
	local some = {}
	for i = 1, MOST_PLACES do
		table.insert(some, places[math.floor((i - 1) * #places / MOST_PLACES) + 1])
	end
	return some
end

-- The town's places by role, for `words` by role and the words of what to
-- `leave` out, all in lower case. A place an id names goes where the id is; otherwise it is
-- the first of ROLES its name says.
function settle.places(game, words, leave)
	local left, known, taken = {}, {}, {}
	for _, id in ipairs(game.words(leave)) do
		left[id] = true
	end
	local by_role, asked = {}, {}
	for _, role in ipairs(settle.ROLES) do
		asked[role] = game.words(words[role] or settle.WORDS[role])
		for _, id in ipairs(asked[role]) do
			taken[id] = taken[id] or role
		end
	end
	for _, role in ipairs(settle.ROLES) do
		local found = game.places(asked[role], left, known)
		if role == "eat" then
			found = game.eateries(found, left)
		end
		local places = {}
		for _, place in ipairs(found) do
			local id = string.lower(place.id)
			if taken[id] == nil or taken[id] == role then
				taken[id] = role
				table.insert(places, place)
			end
		end
		by_role[role] = thinned(places)
	end
	return by_role
end

-- The groups of a town of `many` people who live as `rhythm` says.
function settle.groups(places, many, rhythm)
	return town.groups(town.rhythm(rhythm) or town.RHYTHMS[1], many, {
		work = #places.work > 0,
		out = #places.out > 0,
		eat = #places.eat > 0,
	})
end

-- Makes the town, or changes the one there is, in one change to the game.
-- `ask` is { people, rhythm, names, words, leave, looks, style, palette,
-- minutes }. The changes join `change` where it is given, for its holder to
-- apply. Answers the places and groups it has now.
function settle.make(game, ask, crowds, reason, change)
	local places = settle.places(game, ask.words, ask.leave)
	if #places.home == 0 then
		error("Nothing in this game is called " .. (ask.words.home or settle.WORDS.home) .. ". Say what the homes are called, or give an object its part in the town from its own menu.", 0)
	end
	local world, was = game.world(), game.town()
	local joins = change ~= nil
	change = change or game.changes()
	local scene = game.scene(places.home[1] and game.object(places.home[1].id))

	local looks, drawn = ask.looks, 0
	if looks == nil or #looks == 0 then
		if was and #was.looks > 0 and game.object(was.looks[1]) then
			looks = {}
			for _, id in ipairs(was.looks) do
				table.insert(looks, { id = id })
			end
		else
			looks = game.usual_looks(crowds)
		end
	end
	if looks == nil then
		local persons = people.make(8, ask.style, ask.palette)
		looks = change:people(persons, scene)
		drawn = #persons
	end

	-- A day takes what was asked, else what it takes already, else a
	-- minute of play for each hour.
	local minutes = ask.minutes or (world.day and world.day > 0 and world.day) or 24
	if world.id and world.day ~= minutes then
		change:day_length(world.id, minutes)
	end
	local groups = settle.groups(places, ask.people, ask.rhythm)
	-- A meal takes twenty minutes of the town's day, and there is room for
	-- everybody whose lunch falls together.
	local meal = math.clamp(math.floor(minutes * 60 / 72 + 0.5), 4, 240)
	local room = math.clamp(math.ceil(ask.people * 0.4 / math.max(#places.eat, 1)), 4, 200)
	for _, place in ipairs(places.eat) do
		if place.needs then
			change:serve(place.id, room, meal)
		end
	end
	change:town({
		groups = groups,
		places = places,
		looks = looks,
		names = names.of(ask.names),
		has = { eat = #places.eat > 0 },
	}, scene, was)
	if not joins then
		change:apply(reason)
	end
	return {
		places = places,
		groups = groups,
		minutes = minutes,
		drawn = drawn,
		clock = world.id ~= nil,
		new = was == nil,
	}
end

return settle
