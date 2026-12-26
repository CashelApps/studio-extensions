-- Puts a design on the Dockyard's Design page to work on: one of the kinds,
-- a saved one, a boat in the game or words. It changes no game.

local kit = require("./shared")
local Dock = require("./dock")
local saved = require("./saved")
local Hulls = require("game/hulls")

-- A name no boat in the game has yet.
local function fresh(name, boats)
	local taken = {}
	for _, boat in boats do
		taken[string.lower(boat.name)] = true
	end
	if not taken[string.lower(name)] then
		return name
	end
	local n = 2
	while taken[string.lower(name) .. " " .. n] do
		n += 1
	end
	return name .. " " .. n
end

function run(input)
	local args = input.arguments
	local row = args.row or {}
	local boats = kit.boats()
	local words, name, id, standing = nil, nil, "", nil
	-- A press carries what the whole page holds, so what it names itself
	-- comes first and the page's own words last.
	local open = row.id or args.open
	if args.start then
		if not Hulls.KINDS[args.start] then
			error(`There is no kind of boat called {args.start}. The kinds are {table.concat(Hulls.KIND_NAMES, ", ")}.`, 0)
		end
		words, name = args.start, fresh(Hulls.KINDS[args.start].label, boats)
	elseif args.saved or row.words then
		local one = saved.find(args.saved or row.name)
		if not one then
			error(`There is no saved design called {args.saved or row.name}.`, 0)
		end
		words, name = one.words, fresh(one.name, boats)
	elseif open then
		for _, boat in boats do
			if boat.id == open or boat.name == open then
				words, name, id, standing = boat.settings.design or "sloop", boat.name, boat.id, boat
			end
		end
		if not words then
			error(`{open} isn't one of the Dockyard's boats.`, 0)
		end
	elseif type(args.design) == "string" and string.match(args.design, "%S") then
		words, name = args.design, args.name
	else
		error("Say which design to open: a kind to start from, a saved one, a boat in the game, or words such as: sloop, length 12.", 0)
	end
	local d, wrong = Hulls.read(words)
	if not d then
		error(wrong, 0)
	end
	local values, over = Dock.values(d)
	values.name = name or fresh(Hulls.KINDS[d.kind].label, boats)
	values.boat = id
	values.words = ""
	-- How she handles is the boat's own too, so a refit leaves it as it is.
	values.sailing = if standing and standing.settings.sailing == "hands" then "hands" else "crew"
	values.moors = not standing or standing.settings.moors ~= false
	kit.show(values)
	return {
		says = `{values.name} is on the Design page: {Dock.called(d)}.`
			.. (if #over > 0 then ` Its {table.concat(over, ", ")} went past the end of the sliders, so the page shows the nearest they reach.` else ""),
		design = Hulls.write(d), page = "design",
	}
end
