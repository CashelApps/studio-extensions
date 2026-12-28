-- What stops a game's boats from being sailed, or spoils it, in plain words:
-- each finding says what is wrong, why it matters and which fix the
-- Dockyard has for it.

local kit = require("./shared")
local place = require("./place")
local harbour = require("./harbour")
local Hulls = require("game/hulls")
local Plan = require("game/plan")

local checks = {}

local STOPS, LOOK, IDEA = "Fix this", "Worth a look", "Idea"

local function split(words)
	local out = {}
	for word in string.gmatch(words or "", "[^,]+") do
		local one = string.match(word, "^%s*(.-)%s*$")
		if one ~= "" then
			table.insert(out, one)
		end
	end
	return out
end

-- The parts of a boat its own berth is not blocked by.
function checks.skip(id)
	local out = { id }
	for _, part in { "deck", "top", "port", "starboard", "keel" } do
		table.insert(out, id .. "-" .. part)
	end
	return out
end

-- Everything known of the game's boats, read once: `boats` with their
-- design and place, `waters`, `players` and `problems`.
function checks.look()
	local seen = { boats = {}, problems = {}, waters = {}, players = {}, flat = kit.space() ~= "3d" }
	local function problem(tone, words, why, fix, object)
		table.insert(seen.problems, { tone = tone, words = words, why = why, fix = fix, object = object, fixable = fix ~= nil })
	end
	if seen.flat then
		problem(STOPS, "This is a 2D game", "Boats float, sail and sink in 3D games.")
		return seen
	end
	seen.parts = kit.has_parts()
	seen.waters = kit.waters()
	seen.players = harbour.players()
	if #seen.waters == 0 then
		problem(STOPS, "There is no water", "Boats, weather and races all need some: a sea, a lake or a pool.", "sea")
	end
	if not seen.parts then
		problem(LOOK, "The game hasn't taken the boats' game parts", "They are its rules for sailing, flooding and weather. The first boat brings them too.", "parts")
		return seen
	end

	-- Where each boat is in the world, by id.
	local at, everything = {}, {}
	local main = kit.main()
	local templates, expected = kit.templates(), {}
	for _, object in kit.query({ 'vehicle = "boat"' }, { "collider_size", "mass", "density" }) do
		at[object.id] = object
	end
	local others = place.boats(nil)
	local inputs = main.inputs or {}
	local by_hand = false
	local mine = {}
	for _, boat in kit.boats() do
		mine[boat.id] = boat.object or {}
		local where = at[boat.id]
		local words = boat.settings.design or "sloop"
		local d, wrong = Hulls.read(words)
		local skipper_id, skipper = kit.behaviour(boat.object, kit.SKIPPER)
		local one = { id = boat.id, name = boat.name, design = words, d = d, skipper = skipper_id, skippered = skipper, where = where, settings = boat.settings, behaviour = boat.behaviour, scene = boat.scene, template = templates[boat.id], state = "Afloat", tone = "ok" }
		table.insert(seen.boats, one)
		if d and where and not one.template then
			seen.first = seen.first or one
		end
		by_hand = by_hand or boat.settings.sailing == "hands"
		if not d then
			one.state, one.tone = "Unknown design", "bad"
			problem(STOPS, `{boat.name}'s design doesn't read`, wrong, nil, boat.id)
			continue
		end
		if not where then
			one.state, one.tone = "Not a boat", "bad"
			problem(STOPS, `{boat.name} no longer floats`, "Its Vehicle setting is no longer boat. Refit it to set it up again.", "refit", boat.id)
			continue
		end
		local box = Plan.of(d, Hulls).boxes[1]
		local size = where.fields.collider_size and (where.fields.collider_size.vector3 or where.fields.collider_size.vector)
		if size and (math.abs(size[1] - box.w) > 0.02 or math.abs(size[2] - box.h) > 0.02 or math.abs(size[3] - box.d) > 0.02) then
			one.state, one.tone = "Needs a refit", "warn"
			problem(LOOK, `{boat.name} isn't built to its design`, "Its design was changed and its hull, seats and weights weren't. A refit makes them match.", "refit", boat.id)
		end
		if one.template then
			-- Out of play, so where it lies says nothing.
			one.state = if one.tone == "ok" then "Template" else one.state
			local scene = boat.scene or ""
			expected[scene] = expected[scene] or harbour.expected(boat.scene)
			if not table.find(expected[scene], words) then
				one.state, one.tone = "Template", "warn"
				problem(LOOK, `{boat.name} is a template no Boats to come names`, "The boats your scripts copy from it would sail as plain blocks. The sea can hold a Boats to come that has them drawn as the game starts.", "to_come", boat.id)
			end
		elseif where.parent.kind == "scene" and #seen.waters > 0 then
			local water = place.water(seen.waters, where.position[1], where.position[3])
			local near = {}
			for _, other in others do
				if other.id ~= boat.id then
					table.insert(near, other)
				end
			end
			if not water then
				one.state, one.tone = "Ashore", "bad"
				problem(STOPS, `{boat.name} isn't on any water`, "It would fall as the game starts. It can go to the nearest open water.", "berth", boat.id)
			else
				local needs = place.needs(d)
				local fits, why = place.fits(water, where.position[1], where.position[3], -where.rotation[2], needs, {}, checks.skip(boat.id))
				local high = where.position[2] - water.level - (-Hulls.facts(d, 0).middle)
				if not fits then
					one.state, one.tone = "Aground", "warn"
					problem(LOOK, `{boat.name} {why}`, "It may stick or strike as the game starts. It can go to the nearest open water.", "berth", boat.id)
				elseif math.abs(high) > needs.high + 1 then
					one.state, one.tone = "Off the water", "warn"
					problem(LOOK, `{boat.name} starts {math.floor(math.abs(high) + 0.5)} m {if high > 0 then "above" else "under"} the water`, "It will drop or shoot up as the game starts.", "berth", boat.id)
				end
			end
		end
		if skipper then
			local mode = skipper.mode or "round"
			if mode == "round" then
				local marks = split(skipper.marks)
				if #marks == 0 then
					problem(LOOK, `{boat.name}'s skipper has nowhere to go`, "It sails round marks and has none. Name some, or lay a race.", nil, boat.id)
				end
				for _, mark in marks do
					everything[mark] = everything[mark] or `{boat.name}'s skipper`
				end
			elseif skipper.target and skipper.target ~= "" then
				everything[skipper.target] = everything[skipper.target] or `{boat.name}'s skipper`
			end
		end
	end

	-- Boats of the game's own with a Hull: the water aboard them is kept
	-- where the game floats them by.
	local keeps = ((main.state or {}).car or {}).fields or {}
	seen.hulls = {}
	for _, found in kit.find({ behaviour = kit.HULL }) do
		local object = mine[found.id] or kit.object(found) or {}
		local car = (object.state or {}).car ~= nil
		seen.hulls[found.id] = { name = found.name, car = car, ours = mine[found.id] ~= nil, floats = at[found.id] ~= nil }
		if at[found.id] and not (keeps.flooded and car) then
			problem(STOPS, `{found.name} can't fill with water`, "Its Hull has nowhere to keep the water that comes aboard, so holes would never sink it.", "hull", found.id)
		elseif not at[found.id] and not mine[found.id] then
			problem(LOOK, `{found.name} has a Hull and isn't a boat`, "A Hull holes and sinks an object whose Vehicle is a boat, and does nothing on any other.", nil, found.id)
		end
	end

	-- The races, and whether what they name is there.
	seen.races = {}
	for _, found in kit.find({ behaviour = kit.RACE }) do
		local _, settings = kit.behaviour(kit.object(found), kit.RACE)
		local marks = split(settings and settings.marks)
		table.insert(seen.races, { id = found.id, name = found.name, marks = marks, laps = settings and settings.laps or 2, boats = split(settings and settings.boats) })
		if #marks == 0 then
			problem(LOOK, `{found.name} has no marks`, "A race needs objects to sail round. Name some, or lay a race on the Race page.", nil, found.id)
		end
		for _, set in { marks, split(settings and settings.boats) } do
			for _, name in set do
				everything[name] = everything[name] or found.name
			end
		end
	end
	for name, who in everything do
		local there = false
		for _, line in kit.lines({ name = name }) do
			local one = kit.line(line)
			there = there or one.id == name or one.name == name
		end
		if not there then
			problem(STOPS, `{who} looks for {name}, which isn't in the game`, "It was renamed or taken away. Name another, or lay the race again.")
		end
	end

	-- The people, for the Dockyard's boats and the game's own alike.
	local afloat = #seen.boats > 0
	for _, hull in seen.hulls do
		afloat = afloat or hull.floats
	end
	if afloat then
		if #seen.players == 0 then
			problem(STOPS, "Nobody plays", "There is no player to take a helm." .. (if seen.first then " The Dockyard can add a sailor on the first boat's deck to try her with." else ""), if seen.first then "sailor" else nil)
		else
			local without = harbour.without(kit.CREW)
			if #without > 0 then
				local names = {}
				for _, player in without do
					table.insert(names, player.name)
				end
				problem(LOOK, `{table.concat(names, " and ")} can't crew a boat`, "Without a Crew a player still steers, but can't mend a hole or see the gauges.", "crew")
			end
		end
		local lacks = {}
		for _, action in { "enter", "forward", "back", "left", "right", "boat_work" } do
			if not inputs[action] then
				table.insert(lacks, action)
			end
		end
		if by_hand then
			for _, action in { "sheet_in", "sheet_out" } do
				if not inputs[action] then
					table.insert(lacks, action)
				end
			end
		end
		if #lacks > 0 then
			problem(STOPS, `The game lacks the {if #lacks == 1 then "control" else "controls"} {table.concat(lacks, ", ")}`, "A helm answers to them. The Dockyard gives them keys and pad buttons nothing else uses.", "controls")
		end
		if #seen.boats > 0 and #seen.waters > 0 and not kit.weather() then
			problem(IDEA, "The weather never changes", "A weather plan brings wind, waves, rain and storms.", nil)
		end
	end
	seen.by_hand = by_hand
	local order = { [STOPS] = 1, [LOOK] = 2, [IDEA] = 3 }
	for i, p in seen.problems do
		p.i = i
	end
	table.sort(seen.problems, function(a, b)
		if order[a.tone] ~= order[b.tone] then
			return order[a.tone] < order[b.tone]
		end
		return a.i < b.i
	end)
	for _, p in seen.problems do
		p.i = nil
	end
	return seen
end

local MODES = { round = "sailing round its marks", follow = "keeping station", chase = "giving chase", flee = "running away", hold = "holding its place" }

-- Who has a boat's helm, in words.
function checks.helm(boat, races)
	if not boat.skipper then
		return "a player"
	end
	for _, race in races do
		for _, id in race.boats do
			if id == boat.id then
				return "the game, in the race"
			end
		end
	end
	return "the game, " .. (MODES[boat.skippered.mode or "round"] or "sailing it")
end

return checks
