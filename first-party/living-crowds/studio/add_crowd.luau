-- Add a crowd: fills a street, a square, a stand or a route with people,
-- where the caller says, where the person drew on the stage, or on the
-- floor it was pressed on. A game with nobody to fill it with gets a few
-- people made of plain shapes first. Everything is one change.

local game = require("./cashel/game")
local kinds = require("./core/kinds")
local people = require("./core/people")
local plan = require("./core/plan")
local say = require("./core/say")
local view = require("./core/view")

-- How far round where a player starts the stage shows, to draw on, in a 3D
-- game's metres.
local SEEN = 34

-- What to draw for each kind of place, said before anything is drawn.
local DRAW = {
	streets = "Drag round the part of town they should fill, or make it now to fill every street.",
	area = "Drag round the place they should fill, or across it for its usual size.",
	route = "Drag along the way they should go. End where you began and they go round and round.",
	stand = "Drag along the front row, from one end to the other.",
}

-- A list of places over the ground.
local function route(path, scene)
	if path == nil then
		return nil
	end
	local points = {}
	for _, at in ipairs(path) do
		table.insert(points, game.at(at, scene))
	end
	return points
end

-- The last line drawn on the stage, as points in the world.
local function drawn(pointer)
	local strokes = pointer and pointer.strokes or {}
	local last = strokes[#strokes]
	if last == nil or #last.points == 0 then
		return nil
	end
	return last.points
end

function run(input)
	local args = input.arguments or {}
	local kind = kinds.of(args.kind or "square")
	local flat = game.flat()
	local ask = {
		kind = args.kind or "square",
		full = args.full,
		-- The panel sends both; the number counts where nothing else says.
		people = if args.full == nil or args.full == "exact" then args.how_many else nil,
		name = args.name,
		turn = game.turned(args.turn, kind and kind.place),
		turn_from = game.turned(0, "stand"),
		size = game.size(args.size),
		width = args.width,
		round = args.round,
		day = args.day,
		from = args.from,
		to = args.to,
		noise = args.noise,
	}
	if ask.name == "" then
		ask.name = nil
	end

	-- What it stands on, when it was pressed on something.
	local on = args.on or game.handed(input)
	local under = on and game.object(on, { "shape" })
	if on and under == nil then
		error("There is no object `" .. tostring(on) .. "` to put a crowd on.", 0)
	end
	local scene = game.scene(under)
	if args.watches and args.watches ~= "" then
		local watched = game.object(args.watches)
		if watched == nil then
			error("There is no object `" .. tostring(args.watches) .. "` for them to watch.", 0)
		end
		ask.watched = watched.position
	end

	ask.at = if args.at then game.at(args.at, scene) else nil
	ask.path = route(args.path, scene) or route(drawn(args.pointer), scene)
	if under and ask.at == nil and ask.path == nil then
		local at, size, turn = game.floor(under)
		ask.at = at
		if kind and kind.place == "area" and ask.size == nil and size then
			ask.size, ask.turn = size, ask.turn or turn
		end
	end
	-- A stage looks down on the ground to draw on, and stays there as the
	-- people come.
	local look
	if game.trying(input) then
		local roads = if kind and kind.place == "streets" then game.roads() else nil
		look = game.staged(view.ground(game.laid(game.start()), roads, game.view_reach(SEEN), game.flat() ~= nil)).look
	end
	if (args.pointer or look) and ask.at == nil and ask.path == nil and kind and kind.place ~= "streets" then
		return { says = DRAW[kind.place], look = look }
	end

	local crowds = game.crowds()
	local looks
	if args.looks and #args.looks > 0 then
		looks = {}
		for _, id in ipairs(args.looks) do
			if game.object(id) == nil then
				error("There is no object `" .. tostring(id) .. "` for them to look like.", 0)
			end
			table.insert(looks, { id = id, share = 1 })
		end
	else
		looks = game.usual_looks(crowds)
	end
	if flat then
		-- Pictures of people are as big as the game's own: how much room
		-- they take goes by that.
		ask.view = flat
		ask.unit, ask.seat, ask.row = game.room(looks, game.style(args.style))
	end

	local made, why = plan.make(ask)
	if made == nil then
		error(why, 0)
	end
	if made.place == "streets" and not game.has_roads() then
		error("There are no roads for them to walk beside yet. Draw a road first, or pick an open place such as a square.", 0)
	end
	game.settle(made, scene)
	if ask.watched then
		made.watches = args.watches
	end

	local change = game.changes()
	local met = ""
	if looks == nil then
		local persons = people.make(6, game.style(args.style), args.palette)
		looks = change:people(persons, scene)
		met = string.format(
			" The game had nobody to fill it with, so it also has %d people %s: swap them for your own under People.",
			#persons,
			if flat then "drawn for it" else "made of plain shapes"
		)
	end
	made.looks = looks
	local id = change:crowd(made, scene)
	table.insert(crowds, made)
	local whole = if game.SEEN_WHOLE[made.place] then change:show_whole(crowds) else ""
	change:apply("Living Crowds adds " .. made.name)
	-- The pages about one crowd open on the newest.
	game.show({ crowd = id })

	local unit = game.unit()
	local where = {
		streets = if made.size then "along the streets drawn round" else "along the pavements of every street",
		area = if made.size == nil then ""
			elseif flat == "side" then string.format("along %.0f %s", made.size[1], unit)
			else string.format("in a place %.0f by %.0f %s", made.size[1], made.size[3], unit),
		route = string.format("along %.0f %s of the way", made.long or 0, unit),
		stand = made.size and string.format("in a stand %.0f %s wide", made.size[1], unit) or "",
	}
	return {
		says = string.format("%s has %s %s.%s%s", made.name, say.people(made.people), where[made.place], met, whole),
		crowd = id,
		people = made.people,
		look = look,
	}
end
