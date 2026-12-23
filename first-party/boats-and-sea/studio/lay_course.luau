-- Lays a race on the water in front of a boat: buoys set to the wind, a
-- start line, and rivals the game sails. Pressed again it lays the race
-- anew in place of the last one.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local Dock = require("./dock")
local Course = require("game/course")
local Hulls = require("game/hulls")
local Sails = require("game/sails")
local Sea = require("game/sea")

local LINE = "boat-race"
local RIVALS = { "Gannet", "Puffin", "Tern", "Fulmar", "Curlew", "Razorbill", "Petrel" }
local PAINTS = {
	{ "#c8352b", "#f6ead2" }, { "#2b6fc8", "#ffffff" }, { "#e0a020", "#fff4d0" }, { "#2f8a52", "#f2fff2" },
	{ "#7a3fa8", "#f7ecff" }, { "#1c2a3a", "#ff7a3c" }, { "#e8e2d2", "#d23a3a" },
}
local FLAGS = { "#ffb000", "#3aa0ff", "#ff5a4a", "#48c774", "#c77dff", "#ffffff" }

-- The last race this laid: the id its start line has, or a new one's will
-- have, and everything it put in the game, the line last. A thing of the
-- person's own with a name like it stays.
local function last_race()
	local taken, found = {}, kit.find({ name = LINE })
	for _, one in found do
		taken[one.id] = true
	end
	local line = nil
	for _, one in kit.find({ name = LINE, behaviour = kit.RACE }) do
		if one.id == LINE or string.match(one.id, "^boat%-race%-%d+$") then
			line = line or one.id
		end
	end
	local old, stem = {}, (line or LINE) .. "-"
	for _, one in found do
		local rest = if string.sub(one.id, 1, #stem) == stem then string.sub(one.id, #stem + 1) else ""
		if string.match(rest, "^buoy%d+$") or string.match(rest, "^gate%d+$") or string.match(rest, "^rival%d+$") then
			table.insert(old, one.id)
		end
	end
	if line then
		table.insert(old, line)
	end
	return line or kit.free(taken, LINE), old
end

-- Which way the wind comes from as the game starts.
local function wind_from()
	local _, _, settings = kit.weather()
	if settings then
		local plan = Sea.read_plan(settings.plan or "")
		return plan and plan.steps[1].from or settings.from or 270
	end
	for _, world in kit.query({ "world" }, { "global_wind" }) do
		local wind = world.fields.global_wind
		local v = wind and (wind.vector3 or wind.vector)
		if v and (v[1] ~= 0 or v[3] ~= 0) then
			local _, from = Sea.from_vector(v[1], v[3])
			return from
		end
	end
	return 270
end

-- Whether every mark of `laid` and the way between them is open water.
local function open(water, laid, needs, skip)
	local before = laid.line
	for _, mark in laid.marks do
		if not place.on(water, mark.x, mark.z, 6) or not place.deep(water, mark.x, mark.z, needs, skip) then
			return false
		end
		local dx, dz = mark.x - before.x, mark.z - before.z
		local long = math.sqrt(dx * dx + dz * dz)
		if long > 1 then
			local hit = studio.cast_ray({
				from = { x = before.x, y = water.level - math.min(needs.draws, 1) * 0.5, z = before.z }, toward = { x = dx / long, y = 0, z = dz / long },
				reach = long, scene = water.scene, skip = skip,
			})
			if hit.hit then
				return false
			end
		end
		before = mark
	end
	return true
end

-- The course as near to what was asked as the water has room for: smaller,
-- or turned from the wind, before giving up.
local function lay(water, name, size, from, gate, needs, count, d, at, skip)
	for _, share in { 1, 0.8, 0.62, 0.48, 0.36 } do
		for _, off in { 0, 20, -20, 45, -45, 80, -80, 125, -125, 180 } do
			local turned = (from + off) % 360
			local flat = Course.lay(name, 0, 0, size * share, turned, gate)
			local spot = Course.grid(flat, 1, count, d.length, d.beam)
			local laid = Course.lay(name, at.x - spot.x, at.z - spot.z, size * share, turned, gate)
			if open(water, laid, needs, skip) then
				return laid, size * share, off
			end
		end
	end
	return nil
end

-- One buoy: a float, its pole and a flag in the mark's own colour.
local function buoy(w, id, name, scene, water, at, colour, big)
	local s = if big then 1 else 0.7
	w:object(id, name, { scene = scene })
	w:set(id, { shape = "sphere", scale = { 1.7 * s, 1.4 * s, 1.7 * s }, position = { at.x, water.level + 0.15 * s, at.z }, colour = "#ff6a1f" })
	table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "boats_buoy", kind = kit.BUOY })
	w:give(id, "boats_buoy", { across = 1.7 * s })
	w:object(id .. "-pole", name .. " pole", { object = id })
	w:set(id .. "-pole", { shape = "box", scale = { 0.1 / (1.7 * s), 3.4 / 1.4, 0.1 / (1.7 * s) }, position = { 0, 1.5, 0 }, colour = "#f4f1e8" })
	w:object(id .. "-flag", name .. " flag", { object = id })
	w:set(id .. "-flag", {
		shape = "box", scale = { 1.1 / 1.7, 0.75 / 1.4, 0.05 / 1.7 }, position = { 0.6 / (1.7 * s) * s, 2.45, 0 }, colour = colour,
	})
end

function run(input)
	local args = input.arguments
	harbour.parts(false)
	local name = args.course or "triangle"
	if not Course.COURSES[name] then
		error(`There is no course called {name}. The courses are {table.concat(Course.NAMES, ", ")}.`, 0)
	end
	-- What the last race left goes first.
	local line, old = last_race()
	local gone = kit.templates()
	for _, id in old do
		gone[id] = true
	end
	if args.take_away then
		if #old == 0 then
			return { says = "The Dockyard has no race here to take away." }
		end
		studio.apply_game_edits({ edits = { { edit = "delete_objects", objects = old } }, reason = "Take the race away" })
		return { says = "The race is gone: its line, its buoys and its rivals." }
	end

	-- Whose race it is: the boat named, else the one on the page, else the
	-- first one a player sails.
	local yours, page, first = nil, nil, nil
	for _, boat in kit.boats() do
		if not gone[boat.id] then
			if boat.id == args.course_boat or boat.name == args.course_boat then
				yours = boat
			elseif kit.behaviour(boat.object, kit.SKIPPER) == nil then
				page = page or (boat.id == args.boat and boat) or nil
				first = first or boat
			end
		end
	end
	if args.course_boat and not yours then
		error(`{args.course_boat} isn't one of the Dockyard's boats on the water.`, 0)
	end
	yours = yours or page or first
	if not yours then
		error("Put a boat in the game first: the race is laid in front of her.", 0)
	end
	local d = Hulls.read(yours.settings.design or "sloop") or Hulls.make("sloop", {})
	local here = nil
	for _, object in kit.query({ 'vehicle = "boat"' }, {}, yours.name) do
		if object.id == yours.id then
			here = object
		end
	end
	if not here then
		error(`{yours.name} isn't a boat that floats, so nothing changed.`, 0)
	end
	local at = { x = here.position[1], z = here.position[3] }
	local waters = kit.waters()
	local water = place.water(waters, at.x, at.z)
	if not water then
		error(`{yours.name} lies on no water. Move her to the sea (or run fix_boats) and lay the race again.`, 0)
	end

	local laps = math.clamp(math.floor(args.course_laps or 2), 1, 100)
	local count = math.clamp(math.floor(args.course_rivals or 2), 0, #RIVALS)
	local size = math.clamp(args.course_size or math.max(d.length * 14, 90), 30, 3000)
	local from = if args.course_wind and args.course_wind ~= "as it blows" then Sea.read_direction(args.course_wind) else nil
	from = from or wind_from()
	local rd = d
	if args.course_rival and args.course_rival ~= "the same as yours" then
		local other, wrong = Hulls.read(args.course_rival)
		if not other then
			error(wrong, 0)
		end
		rd = other
	end
	local wide = if rd.length > d.length then rd else d
	local needs = place.needs(d)
	needs.draws = math.max(needs.draws, place.needs(rd).draws)
	local gate = math.max(wide.beam * 2, math.min(count + 1, 4) * math.max(wide.beam * 2.4, wide.beam + 5, wide.length) / 2 + 2)
	local start = place.start()
	local skip = { yours.id }
	for _, part in { "deck", "top", "port", "starboard", "keel" } do
		table.insert(skip, yours.id .. "-" .. part)
	end
	if start then
		table.insert(skip, start.id)
	end
	for _, id in old do
		if #skip < 32 then
			table.insert(skip, id)
		end
	end
	local laid, long, off = lay(water, name, size, from, gate, needs, count + 1, wide, at, skip)
	if not laid then
		error(`There isn't room for that course on {water.name} by {yours.name}. Try a smaller one, or move her to more open water.`, 0)
	end

	local w = yard.writer()
	if #old > 0 then
		table.insert(w.edits, { edit = "delete_objects", objects = old })
	end
	local scene = water.scene or harbour.scene(waters)
	local ids = {}
	for i, mark in laid.marks do
		if i < #laid.marks then
			local id = `{line}-buoy{i}`
			buoy(w, id, `Race buoy {i}`, scene, water, mark, FLAGS[(i - 1) % #FLAGS + 1], true)
			table.insert(ids, id)
		end
	end
	for i, post in laid.gate do
		buoy(w, `{line}-gate{i}`, `Start line buoy {i}`, scene, water, post, "#f4f1e8", false)
	end
	table.insert(ids, line)
	local marks = table.concat(ids, ", ")
	local reach = math.max(gate, wide.length * 1.4, 14)

	-- Yours turns to face the first mark where she lies; the rivals wait
	-- beside and behind her.
	local racing = { yours.id }
	local bow = Course.points(laid, from, if d.sail > 0 then Sails.RIGS[d.rig].upwind else 180)
	if place.fits(water, at.x, at.z, bow, needs, {}, skip) then
		w:set(yours.id, { rotation = { 0, -bow, 0 } })
		harbour.stand(w, d, here.position, bow, harbour.aboard(d, here.position, harbour.heading(here.rotation)))
	end
	yard.materials(w, kit.main().materials or {})
	yard.car(w, (kit.main().state or {}).car)
	local short = 0
	bow = Course.points(laid, from, if rd.sail > 0 then Sails.RIGS[rd.rig].upwind else 180)
	for i = 1, count do
		local spot = Course.grid(laid, i + 1, count + 1, wide.length, wide.beam)
		if place.fits(water, spot.x, spot.z, bow, place.needs(rd), {}, skip) then
			local id = `{line}-rival{i}`
			local dressed = Hulls.read(Hulls.write(rd))
			dressed.paint, dressed.cloth = PAINTS[(i - 1) % #PAINTS + 1][1], PAINTS[(i - 1) % #PAINTS + 1][2]
			yard.build(w, dressed, id, RIVALS[i], { scene = scene }, { spot.x, water.level, spot.z }, bow, {}, { toughness = kit.tough(rd) })
			table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "boats_skipper", kind = kit.SKIPPER })
			w:give(id, "boats_skipper", { mode = "round", marks = marks, reach = math.max(reach * 0.7, 12), throttle = 0.95 - i * 0.05 })
			table.insert(w.edits, { edit = "set_setting", target = { on = "behaviour", object = id, behaviour = "boats_skipper", key = "laps" }, value = { int = laps } })
			table.insert(racing, id)
		else
			short += 1
		end
	end

	w:object(line, "Boat race", { scene = scene })
	w:set(line, { position = { laid.line.x, water.level, laid.line.z } })
	table.insert(w.edits, { edit = "attach_behaviour", object = line, behaviour = "boats_race", kind = kit.RACE })
	w:give(line, "boats_race", { marks = marks, reach = reach, countdown = args.course_countdown or 5, boats = table.concat(racing, ", ") })
	table.insert(w.edits, { edit = "set_setting", target = { on = "behaviour", object = line, behaviour = "boats_race", key = "laps" }, value = { int = laps } })
	harbour.controls(w, false)
	harbour.crew(w, true)
	studio.apply_game_edits({ edits = w.edits, reason = "Lay a boat race" })

	local says = {
		`{Course.COURSES[name].name}: {#laid.marks - 1} {if #laid.marks == 2 then "buoy" else "buoys"} over {Dock.metres(long)}, {laps} {if laps == 1 then "lap" else "laps"}, laid from {yours.name}'s bow.`,
	}
	if #racing > 1 then
		table.insert(says, `{#racing - 1} {if #racing == 2 then "rival waits" else "rivals wait"} on the line; the count starts when a player takes the helm.`)
	end
	if long < size - 1 then
		table.insert(says, `It is smaller than the {Dock.metres(size)} asked for, to fit the water.`)
	end
	if off ~= 0 then
		table.insert(says, `It lies {math.abs(off)}° off the wind to keep clear of land.`)
	end
	if short > 0 then
		table.insert(says, `{short} more had no room behind the line.`)
	end
	return { says = table.concat(says, " "), race = line, page = "fleet" }
end
