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

-- What to draw for each kind of place, said before anything is drawn.
local DRAW = {
	streets = "Drag round the part of town they should fill, or make it now to fill every street.",
	area = "Drag round the place they should fill, or across it for its usual size.",
	route = "Drag along the way they should go. End where you began and they go round and round.",
	stand = "Drag along the front row, from one end to the other.",
}

-- A place as { x, y, z }, its height found on the ground when left out.
local function place(at, scene)
	if at == nil then
		return nil
	elseif #at == 2 then
		return { at[1], game.ground(at[1], at[2], scene, 0), at[2] }
	end
	return { at[1], at[2], at[3] }
end

local function route(path, scene)
	if path == nil then
		return nil
	end
	local points = {}
	for _, at in ipairs(path) do
		table.insert(points, place(at, scene))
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
	game.needs_3d()
	local args = input.arguments or {}
	local kind = kinds.of(args.kind or "square")
	local ask = {
		kind = args.kind or "square",
		full = args.full,
		-- The panel sends both; the number counts where nothing else says.
		people = if args.full == nil or args.full == "exact" then args.how_many else nil,
		name = args.name,
		turn = args.turn,
		size = args.size,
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

	ask.at = place(args.at, scene)
	ask.path = route(args.path, scene) or drawn(args.pointer)
	if under and ask.at == nil and ask.path == nil then
		ask.at = { under.position[1], under.position[2], under.position[3] }
		local across, along = math.abs(under.scale[1]), math.abs(under.scale[3])
		local floor = under.values.shape == "plane" or under.values.shape == "box"
		if floor then
			if under.values.shape == "box" then
				ask.at[2] += math.abs(under.scale[2]) / 2
			end
			if kind and kind.place == "area" and ask.size == nil and across > 3 and along > 3 then
				ask.size = { across, 0, along }
				ask.turn = ask.turn or game.heading(under.rotation)
			end
		end
	end
	-- A stage looks down on the ground to draw on, and stays there as the
	-- people come.
	local look
	if game.trying(input) then
		look = view.ground(game.start(), if kind and kind.place == "streets" then game.roads() else nil)
	end
	if (args.pointer or look) and ask.at == nil and ask.path == nil and kind and kind.place ~= "streets" then
		return { says = DRAW[kind.place], look = look }
	end

	local made, why = plan.make(ask)
	if made == nil then
		error(why, 0)
	end
	if made.place == "streets" and not game.has_roads() then
		error("There are no roads for them to walk beside yet. Draw a road first, or pick an open place such as a square.", 0)
	end
	if ask.watched then
		made.watches = args.watches
	end

	local crowds = game.crowds()
	local change = game.changes()
	local met = ""
	made.looks = nil
	if args.looks and #args.looks > 0 then
		made.looks = {}
		for _, id in ipairs(args.looks) do
			if game.object(id) == nil then
				error("There is no object `" .. tostring(id) .. "` for them to look like.", 0)
			end
			table.insert(made.looks, { id = id, share = 1 })
		end
	else
		made.looks = game.usual_looks(crowds)
	end
	if made.looks == nil then
		local persons = people.make(6, args.style, args.palette)
		made.looks = change:people(persons, scene)
		met = string.format(" The game had nobody to fill it with, so it also has %d people made of plain shapes: swap them for your own under People.", #persons)
	end
	local id = change:crowd(made, scene)
	table.insert(crowds, made)
	local whole = if game.SEEN_WHOLE[made.place] then change:show_whole(crowds) else ""
	change:apply("Living Crowds adds " .. made.name)
	-- The pages about one crowd open on the newest.
	game.show({ crowd = id })

	local where = {
		streets = if made.size then "along the streets drawn round" else "along the pavements of every street",
		area = made.size and string.format("in a place %.0f by %.0f metres", made.size[1], made.size[3]) or "",
		route = string.format("along %.0f metres of the way", made.long or 0),
		stand = made.size and string.format("in a stand %.0f metres wide", made.size[1]) or "",
	}
	return {
		says = string.format("%s has %s %s.%s%s", made.name, say.people(made.people), where[made.place], met, whole),
		crowd = id,
		people = made.people,
		look = look,
	}
end
