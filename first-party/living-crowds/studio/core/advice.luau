-- What is wrong with a game's crowds, or could be better, in words anybody
-- can act on. Each finding is { level = "error", "warning" or "info",
-- crowd = its id, title, words, page = where to put it right }.

local days = require("./days")
local kinds = require("./kinds")
local paths = require("./paths")

local advice = {}

-- The most crowds, and people in all of them, that a game keeps.
advice.MOST_CROWDS = 256
advice.MOST_PEOPLE = 100000

-- How many people a crowd's place has room for, or nil when that depends
-- on the streets.
function advice.room(crowd)
	if crowd.place == "stand" then
		return kinds.seats(crowd.size, crowd.seat, crowd.row)
	elseif crowd.place == "area" then
		return math.floor(crowd.size[1] * (crowd.deep or crowd.size[3]) * kinds.FULLEST)
	elseif crowd.place == "route" then
		return math.floor(paths.length(crowd.points, crowd.round) * math.min(crowd.width, crowd.deep or math.huge) * kinds.FULLEST)
	end
	return nil
end

-- Checks `crowds` for a game that starts at `hour` and has roads or not.
function advice.check(crowds, hour, has_roads)
	local found = {}
	local function say(level, crowd, title, words, page)
		table.insert(found, { level = level, crowd = crowd and crowd.id, title = title, words = words, page = page })
	end
	local people = 0
	for _, crowd in ipairs(crowds) do
		local called = "“" .. crowd.name .. "”"
		people += crowd.people
		if #crowd.looks == 0 then
			say("error", crowd, "Nobody is drawn in " .. called, "It says nothing about who its people are. Make some people, or pick characters the game has.", "people")
		elseif crowd.missing and #crowd.missing > 0 then
			say("error", crowd, called .. " names people the game doesn't have", "It is missing " .. table.concat(crowd.missing, ", ") .. ".", "people")
		elseif #crowd.looks == 1 and crowd.people > 30 and not crowd.varied then
			say("info", crowd, "Everyone in " .. called .. " looks the same", "Two or three more kinds of person, or a few clothes' colours, make a crowd look real.", "people")
		end
		if crowd.place == "route" and #crowd.points < 2 then
			say("error", crowd, called .. " has no way to go", "A route needs at least two points. Draw its line again.", "place")
		elseif crowd.place == "streets" and not has_roads then
			say("error", crowd, called .. " has no streets to walk", "It follows the pavements of the game's roads, and there are none yet. Draw a road, or use an open place instead.", "place")
		else
			local room = advice.room(crowd)
			if room and crowd.people > room then
				say("warning", crowd, called .. " is too small for its people", string.format("It asks for %d and has room for about %d. Make it bigger or ask for fewer.", crowd.people, room), "place")
			end
		end
		if crowd.people == 0 then
			say("warning", crowd, called .. " has no people", "Give it some people, or take it away.", "place")
		elseif days.at(crowd.hours, hour) <= 0.01 then
			say("info", crowd, called .. " is empty when the game starts", "Nobody is about at " .. days.clock(hour) .. ". They come later in the day.", "day")
		end
	end
	if #crowds > advice.MOST_CROWDS then
		say("error", nil, "There are too many crowds", string.format("A scene keeps %d of them and this one has %d. Join some of them into one.", advice.MOST_CROWDS, #crowds), "place")
	end
	if people > advice.MOST_PEOPLE then
		say("error", nil, "There are too many people", string.format("A scene keeps %d in all its crowds and this one asks for %d.", advice.MOST_PEOPLE, people), "place")
	end
	local order = { error = 1, warning = 2, info = 3 }
	local at = {}
	for i, finding in ipairs(found) do
		at[finding] = i
	end
	table.sort(found, function(a, b)
		if a.level ~= b.level then
			return order[a.level] < order[b.level]
		end
		return at[a] < at[b]
	end)
	return found
end

return advice
