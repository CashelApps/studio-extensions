-- Puts a boat in the game from the Dockyard's sliders or a design in words:
-- a new one on the nearest open water to the player, or an old one of the
-- same name built over again where it lies.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local Dock = require("./dock")
local Hulls = require("game/hulls")

-- The boat this press is about, among the game's own: the one `args.boat`
-- names, or the one that has `name`.
local function standing(args, name)
	if args.another then
		return nil
	end
	local boats = kit.boats()
	local same = nil
	for _, boat in boats do
		if string.lower(boat.name) == string.lower(name) then
			if boat.id == args.boat then
				return boat
			end
			same = same or boat
		end
	end
	return same
end

-- Where the person put her: a picture's pointer, or the words' `at`.
local function asked(args)
	local pointer = args.pointer
	local moved = pointer and pointer.moved and pointer.moved[#pointer.moved]
	if moved then
		return moved.position[1], moved.position[3], -((moved.rotation or {})[2] or 0)
	end
	local picked = pointer and pointer.picked and pointer.picked[#pointer.picked]
	if picked then
		return picked.point[1], picked.point[3], args.facing
	end
	if args.at then
		return args.at.x, args.at.z, args.facing
	end
	return nil, nil, args.facing
end

local function refit(w, d, boat, args)
	local settings = {}
	for _, key in { "sailing", "moors" } do
		if args[key] ~= nil then
			settings[key] = args[key]
		end
	end
	yard.refit(w, d, boat.id, boat.name, boat.behaviour, yard.parts_of(boat.id), settings)
	-- A hull nobody has toughened takes the knocks its new kind takes.
	local old = Hulls.read(boat.settings.design or "sloop") or d
	local hull, has = kit.behaviour(boat.object, kit.HULL)
	if hull and has.toughness == kit.tough(old) then
		w:give(boat.id, hull, { toughness = kit.tough(d) })
	end
	local where = nil
	for _, object in kit.query({ 'vehicle = "boat"' }, {}, boat.name) do
		if object.id == boat.id then
			where = object
		end
	end
	if not where then
		return "where she lay"
	end
	local x, z, facing = asked(args)
	x, z = x or where.position[1], z or where.position[3]
	local water = place.water(kit.waters(), x, z)
	if where.parent.kind == "scene" and water then
		local heading = harbour.heading(where.rotation)
		local aboard = harbour.aboard(old, where.position, heading)
		local at = { x, water.level + yard.height(d), z }
		w:set(boat.id, if facing then { position = at, rotation = { 0, -facing, 0 } } else { position = at })
		harbour.stand(w, d, at, facing or heading, aboard)
	end
	return if facing then "where you put her" else "where she lay"
end

local function launch(w, d, name, args)
	local waters = kit.waters()
	if #waters == 0 then
		error(`{name} needs water to float on and this game has none. Press Add a sea (or run add_sea), or put a water object in the game, then press again.`, 0)
	end
	local start = place.start()
	local from = start or { x = 0, y = 0, z = 0, name = "the middle of the game" }
	local x, z, facing = asked(args)
	local needs = place.needs(d)
	local others = place.boats(nil)
	local berth = place.berth(waters, x or from.x, z or from.z, needs, others, start and { start.id } or nil)
	if not berth then
		error(`{name} draws {Dock.metres(needs.draws)} of water and is {Dock.metres(needs.long)} long, and no open water that deep and clear lies within a mile. A smaller or shallower boat may fit, or deepen the water.`, 0)
	end
	local heading = facing or berth.heading
	if facing and not place.fits(berth.water, berth.x, berth.z, facing, needs, others) then
		heading = berth.heading
	end
	local taken = {}
	for _, line in kit.lines({ name = kit.slug(name) }) do
		taken[kit.line(line).id] = true
	end
	local id = kit.free(taken, kit.slug(name))
	yard.build(w, d, id, name, { scene = berth.water.scene or harbour.scene(waters) }, { berth.x, berth.water.level, berth.z }, heading, {
		sailing = args.sailing, moors = args.moors,
	}, { toughness = kit.tough(d) })
	return id, place.from(berth.x, berth.z, from.x, from.z, if start then "the player" else from.name)
end

function run(input)
	local args = input.arguments
	harbour.parts(args.trial)
	local d = kit.design(args, Dock)
	local name = string.match(args.name or "", "^%s*(.-)%s*$")
	if name == "" then
		name = Hulls.KINDS[d.kind].label
	end
	name = string.sub(name, 1, 40)

	local main = kit.main()
	local w = yard.writer()
	yard.materials(w, main.materials or {})
	yard.car(w, (main.state or {}).car)
	local boat = standing(args, name)
	local id, where, reason
	if boat then
		id, where = boat.id, refit(w, d, boat, args)
		reason = `Refit {boat.name}`
	else
		id, where = launch(w, d, name, args)
		reason = `Launch {name}`
	end
	if args.trial then
		studio.apply_game_edits({ edits = w.edits, reason = "Try " .. name })
		return { says = `{name}, tried on the water.` }
	end

	local keys = harbour.controls(w, args.sailing == "hands")
	local crewed = harbour.crew(w, false)
	studio.apply_game_edits({ edits = w.edits, reason = reason })
	kit.show({ name = name, boat = id })

	local says = { if boat then `{name} is refitted as {Dock.called(d)} {where}.` else `{name}, {Dock.called(d)}, lies {where}.` }
	if #harbour.players() == 0 then
		table.insert(says, "The game has no player yet to take her helm.")
	else
		table.insert(says, `Walk up to her helm and press {keys.enter}; {keys.boat_work} mends a hole or bails.`)
	end
	if #crewed > 0 then
		table.insert(says, if #crewed == 1 then `{crewed[1].name} can crew a boat now.` else `{#crewed} players can crew a boat now.`)
	end
	if #w.added > 0 then
		table.insert(says, `Added the controls it needs: {string.lower(table.concat(w.added, "; "))}.`)
	end
	return { says = table.concat(says, " "), boat = id, name = name, page = "fleet" }
end
