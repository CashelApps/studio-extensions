-- Read crowds: what the popup shows, read afresh whenever the game changes.
-- It changes nothing.

local advice = require("./core/advice")
local days = require("./core/days")
local game = require("./cashel/game")
local map = require("./core/map")

-- A whole number with its thousands apart.
local function count(n)
	local words = string.format("%d", n)
	while true do
		local apart, times = string.gsub(words, "^(-?%d+)(%d%d%d)", "%1,%2")
		words = apart
		if times == 0 then
			return words
		end
	end
end

local function people(n)
	return if n == 1 then "1 person" else count(n) .. " people"
end

local WHERE = {
	streets = "on the pavements",
	area = "in an open place",
	route = "along a route",
	stand = "in a stand",
}

-- The first `most` of a list.
local function first(list, most)
	return table.move(list, 1, math.min(#list, most), 1, {})
end

function run(input)
	local args = input.arguments or {}
	local crowds, by_id, stops = game.crowds()
	local world = game.world()
	local cast = game.templates()
	local names, varied = {}, {}
	for _, look in ipairs(cast) do
		names[look.id] = look.name
		varied[look.id] = look.varied
	end

	local total, now = 0, 0
	local list = {}
	local by_hour = {}
	for hour = 0, 24 do
		by_hour[hour + 1] = { hour = hour, people = 0 }
	end
	for _, crowd in ipairs(crowds) do
		crowd.missing = {}
		for _, look in ipairs(crowd.looks) do
			if names[look.id] == nil then
				table.insert(crowd.missing, look.id)
			end
			crowd.varied = crowd.varied or varied[look.id]
		end
		local about = math.floor(crowd.people * days.at(crowd.hours, world.hour) + 0.5)
		total += crowd.people
		now += about
		for _, row in ipairs(by_hour) do
			row.people += math.floor(crowd.people * days.at(crowd.hours, row.hour) + 0.5)
		end
		table.insert(list, {
			id = crowd.id,
			name = crowd.name,
			icon = map.ICONS[crowd.place],
			colour = if crowd.id == args.crowd then "blue" else "gray",
			words = string.format("%s %s, %s about at %s", people(crowd.people), WHERE[crowd.place], count(about), days.clock(world.hour)),
		})
	end

	local roads = game.has_roads()
	local findings = {}
	for i, finding in ipairs(advice.check(crowds, world.hour, roads)) do
		if i <= 8 then
			table.insert(findings, {
				status = finding.level,
				title = finding.title,
				words = finding.words,
				crowd = finding.crowd or "",
				page = finding.page,
			})
		end
	end

	-- The crowd chosen in the popup, and who could still join it.
	local chosen = args.crowd and by_id[args.crowd]
	local looks, others = {}, {}
	local own_day = {}
	if chosen then
		for hour = 0, 24 do
			table.insert(own_day, { hour = hour, people = math.floor(chosen.people * days.at(chosen.hours, hour) + 0.5) })
		end
		local shares, wears = 0, {}
		for _, look in ipairs(chosen.looks) do
			shares += look.share
			wears[look.id] = true
		end
		for _, look in ipairs(chosen.looks) do
			table.insert(looks, {
				id = look.id,
				name = names[look.id] or look.id,
				words = if names[look.id] then string.format("%.0f in 100", look.share / math.max(shares, 1e-9) * 100) else "Not in the game",
			})
		end
		for _, look in ipairs(cast) do
			if not wears[look.id] then
				table.insert(others, { id = look.id, name = look.name })
			end
		end
	end

	local shown = math.min(world.figures, world.flat or world.figures)
	local cars = game.cars()
	for _, car in ipairs(cars) do
		car.words = if car.driver then "Ready to drive" else "Gets a driver when you add traffic"
	end
	local reactions = game.carrying("cue")
	local traffic = game.traffic()
	return {
		some = #crowds > 0,
		none = #crowds == 0,
		crowds = #crowds,
		stops = #stops,
		people = count(total),
		now = count(now),
		now_number = now,
		now_words = string.format("%s of %s are about at %s, when the game starts.", count(now), people(total), days.clock(world.hour)),
		list = first(list, 40),
		findings = findings,
		problems = #findings,
		fine = #findings == 0 and #crowds > 0,
		day = by_hour,
		chosen = chosen and {
			id = chosen.id,
			name = chosen.name,
			words = string.format("%s %s", people(chosen.people), WHERE[chosen.place]),
			hours = days.say(chosen.hours),
			paints = chosen.place == "streets" or chosen.place == "area",
		},
		unchosen = chosen == nil,
		chosen_day = own_day,
		looks = first(looks, 32),
		others = first(others, 24),
		others_some = #others > 0,
		nobody = #cast == 0,
		reactions = first(reactions, 24),
		no_reactions = #reactions == 0,
		roads = roads,
		no_roads = not roads,
		cars = first(cars, 24),
		no_cars = #cars == 0,
		traffic = traffic and { id = traffic.id, name = traffic.name },
		most_drawn = world.figures,
		most_drawn_words = people(world.figures),
		-- A 2D game draws whoever is in its picture, near or far.
		sees_far = world.distance ~= nil,
		seen_from = world.distance,
		seen_from_words = if world.distance then string.format("%g metres away", world.distance) else "The whole picture",
		flat = game.flat() ~= nil,
		drawn = math.min(now, shown),
		over = now > shown,
		over_words = string.format(
			"%s people may be about, and at most %s are drawn at once%s, so some may not show.",
			count(now),
			count(shown),
			if shown < world.figures then " by this game's flat camera" else ""
		),
	}
end
