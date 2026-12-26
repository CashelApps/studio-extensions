-- Puts a boat in the game from the Dockyard's sliders or a design in words:
-- a new one on the nearest open water to the player, or an old one of the
-- same name built over again where it lies.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local Dock = require("./dock")
local stage = require("./stage")
local Hulls = require("game/hulls")

-- The boat this press is about, among the game's own: the one `args.boat`
-- names, or the one that has `name`.
local function standing(args, name)
	if args.another then
		return nil
	end
	local same = nil
	for _, boat in kit.boats() do
		if string.lower(boat.name) == string.lower(name) or (name == "" and boat.id == args.boat) then
			if boat.id == args.boat then
				return boat
			end
			same = same or boat
		end
	end
	return same
end

-- What to build: the design in words or the sliders', and for a boat that
-- stands, whatever they leave out as she has it.
local function wanted(args, boat)
	local old = boat and Hulls.read(boat.settings.design or "sloop")
	if not old or (args.kind and args.kind ~= old.kind) or string.match(args.design or "", "%S") then
		return kit.design(args, Dock)
	end
	local values, over = Dock.values(old)
	local before = table.clone(values)
	local some = false
	for key in values do
		if args[key] ~= nil then
			values[key] = args[key]
			some = true
		end
	end
	if not some then
		return old
	end
	-- What she has past the sliders' ends stays too, unless its slider moved.
	local kept = {}
	for _, key in over do
		local slider = if key == "length" then "size" else key .. "_share"
		if args[slider] == nil or args[slider] == before[slider] then
			kept[key] = old[key]
		end
	end
	return Dock.design(values, kept)
end

-- Has the copies of a template drawn to its new design as the game starts,
-- and no longer to its old one unless another boat still has that.
local function to_come(w, d, boat)
	local new, old = Hulls.write(d), boat.settings.design
	for _, other in kit.boats() do
		if old == new or (other.id ~= boat.id and other.settings.design == old) then
			old = nil
		end
	end
	harbour.expect(w, kit.waters(), boat.scene, { new }, old)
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

-- What a press says of how she handles, as the Boat part's own settings.
local function handles(args)
	return { sailing = if args.sailing == "crew" then "auto" else args.sailing, moors = args.moors }
end

local function refit(w, d, boat, args)
	local settings = handles(args)
	if boat.settings.sailing == "none" and args.sailing ~= "hands" then
		settings.sailing = nil
	end
	yard.refit(w, d, boat.id, boat.name, boat.behaviour, settings)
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
		return "where she lay", nil
	end
	local x, z, facing = asked(args)
	x, z = x or where.position[1], z or where.position[3]
	local water = place.water(kit.waters(), x, z)
	local heading = harbour.heading(where.rotation)
	local lies = nil
	if where.parent.kind == "scene" and water then
		local aboard = harbour.aboard(old, where.position, heading)
		local at = { x, water.level + yard.height(d), z }
		w:set(boat.id, if facing then { position = at, rotation = { 0, -facing, 0 } } else { position = at })
		harbour.stand(w, d, at, facing or heading, aboard)
		lies = { at = at, heading = facing or heading, level = water.level, scene = where.parent.id }
	end
	return if facing then "where you put her" else "where she lay", lies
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
	yard.build(w, d, id, name, { scene = berth.water.scene or harbour.scene(waters) }, { berth.x, berth.water.level, berth.z }, heading, handles(args), { toughness = kit.tough(d) })
	return id, place.from(berth.x, berth.z, from.x, from.z, if start then "the player" else from.name), {
		at = { berth.x, berth.water.level + yard.height(d), berth.z }, heading = heading, level = berth.water.level, scene = berth.water.scene,
	}
end

function run(input)
	local args = input.arguments
	harbour.parts(args.trial)
	local name = string.match(args.name or "", "^%s*(.-)%s*$")
	local boat = standing(args, name)
	if not boat and name == "" then
		name = Hulls.KINDS[kit.design(args, Dock).kind].label
		boat = standing(args, name)
	end
	local d = wanted(args, boat)
	name = string.sub(name, 1, 40)

	local main = kit.main()
	local w = yard.writer()
	yard.materials(w, main.materials or {})
	yard.car(w, (main.state or {}).car)
	local id, where, lies, reason
	if boat then
		id = boat.id
		where, lies = refit(w, d, boat, args)
		if kit.templates()[boat.id] then
			to_come(w, d, boat)
		end
		reason = `Refit {boat.name}`
	else
		id, where, lies = launch(w, d, name, args)
		reason = `Launch {name}`
	end
	local keys = harbour.controls(w, args.sailing == "hands")
	local crewed = harbour.crew(w, false)
	studio.apply_game_edits({ edits = w.edits, reason = reason })
	if not args.trial then
		-- A boat asked for in words is on the page's sliders from now on, or
		-- they would refit her as the boat they last showed.
		local show = if args.kind or string.match(args.design or "", "%S") then Dock.values(d) else {}
		show.name, show.boat, show.sailing, show.moors = name, id, args.sailing, args.moors
		pcall(kit.show, show)
	end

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
	local answer = { says = table.concat(says, " "), boat = id, name = name }
	if args.trial and lies then
		-- On the stage she is seen from off her bow, with her sizes on her.
		harbour.in_view(lies.scene)
		stage.lens(harbour.lens())
		local toward = place.sight(lies.at[1], lies.at[3], math.max(d.length * 2, lies.at[2] * 2), lies.heading + 118, place.boats(id))
		local drawings, look = stage.sizes(Dock.know(d), lies.at, lies.heading, lies.level, toward)
		answer.look = look
		answer.drawings = if args.marks == false then nil else drawings
		-- The views go round her, whichever way she lies.
		answer.stage = { turned = -lies.heading }
	end
	return answer
end
