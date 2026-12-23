-- The shipyard: writes a design as a boat in a Cashel game. plan.luau says
-- what the boat is made of, in no engine's words; this writes each part as
-- a game object, with the engine's own boat settings on the hull.
--
-- To carry the plugin to another engine, write this file again there.

local kit = require("./shared")
local pose = require("./pose")
local Hulls = require("game/hulls")
local Shapes = require("game/shapes")
local Plan = require("game/plan")

local yard = {}

local HULL_LOOK, SAIL_LOOK = "boats-hull", "boats-sail"

-- What the engine's own boat keeps while it floats, for the behaviour to
-- fill its holds by.
local KILOS = { kind = "number", min = 0, max = 100000000, step = 0.01 }
local CAR_FIELDS = {
	flooded = { "Water aboard, kilograms", KILOS, { number = 0 } },
	depth = { "How deep its keel is, metres", KILOS, { number = 0 } },
	engine = { "Engine running", { kind = "bool" }, { bool = true } },
	starts = { "Engine free to start", { kind = "bool" }, { bool = true } },
}

local function round(x, places)
	local by = 10 ^ (places or 4)
	return math.floor(x * by + 0.5) / by
end

-- The parts the yard makes under a boat, by the end of their ids. Anything
-- else a person hangs on the boat is theirs, and a refit leaves it be.
local MADE = { "look", "deck", "top", "port", "starboard", "prop", "prop%d", "rudder", "helm", "seat%d+", "keel", "jib", "sail%d+", "boom%d+", "gaff%d+", "yard%d+" }
function yard.made(boat, id)
	local stem = boat .. "-"
	if string.sub(id, 1, #stem) ~= stem then
		return false
	end
	local rest = string.sub(id, #stem + 1)
	for _, pattern in MADE do
		if string.match(rest, "^" .. pattern .. "$") then
			return true
		end
	end
	return false
end

-- What a refit of boat `id` finds on her: the ids of the parts the yard
-- made (`made`), and whatever a person hung on one of those (`hung`), each
-- with the place it would have on the boat herself.
local function aboard(id)
	local made, by, all = {}, {}, kit.query(nil, {}, nil, id)
	for _, object in all do
		if yard.made(id, object.id) then
			table.insert(made, object.id)
			by[object.id] = true
		end
	end
	local hung = {}
	for _, object in all do
		if by[object.parent.id] and not by[object.id] then
			table.insert(hung, object)
		end
	end
	for _, boat in if #hung > 0 then kit.query(nil, {}, id) else {} do
		if boat.id == id then
			for i, object in hung do
				local at, turn = pose.inside(boat, object)
				hung[i] = { id = object.id, position = at, rotation = turn, scale = object.scale }
			end
		end
	end
	return made, hung
end

-- What people read a part's name as.
local PART_NAMES = { look = "hull", top = "deckhouse", port = "port hull", starboard = "starboard hull", prop = "propeller", prop1 = "port propeller", prop2 = "starboard propeller", rudder = "rudder", helm = "helm", keel = "list weight", jib = "jib" }
local function part_name(name, part)
	local word, number = string.match(part, "^(%a+)(%d*)$")
	return name .. " " .. (PART_NAMES[part] or (word .. (if number ~= "" then " " .. number else "")))
end

local Writer = {}
Writer.__index = Writer

function Writer:object(id, name, parent)
	table.insert(self.edits, { edit = "create_object", object = id, name = name, parent = parent })
end

function Writer:set(id, settings)
	local keys = {}
	for k in settings do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, key in keys do
		local v = settings[key]
		if type(v) == "table" and v[1] then
			local rounded = {}
			for i, x in v do
				rounded[i] = round(x)
			end
			v = rounded
		elseif type(v) == "number" then
			v = round(v)
		end
		table.insert(self.edits, { edit = "set_setting", target = { on = "object", object = id, key = key }, value = kit.value(v) })
	end
end

function Writer:give(id, behaviour, settings)
	local keys = {}
	for k in settings do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, key in keys do
		table.insert(self.edits, { edit = "set_setting", target = { on = "behaviour", object = id, behaviour = behaviour, key = key }, value = kit.value(settings[key]) })
	end
end

function yard.writer()
	return setmetatable({ edits = {}, added = {} }, Writer)
end

-- The two materials every boat wears, once for the game: a look the person
-- has changed since stays theirs. The colours are each design's own,
-- painted on its corners.
function yard.materials(w, written)
	if written[HULL_LOOK] and written[SAIL_LOOK] then
		return
	end
	table.insert(w.edits, { edit = "set_material", material = HULL_LOOK, definition = {
		name = "Boat hull", colour = "#ffffffff", vertex_colours = true, roughness = 0.42, metalness = 0,
	} })
	table.insert(w.edits, { edit = "set_material", material = SAIL_LOOK, definition = {
		name = "Sailcloth", colour = "#ffffffff", vertex_colours = true, roughness = 0.86, metalness = 0, double_sided = true,
		vertex_shader = "cashel-boats_and_sea-sail", vertex_reach = 16,
		uniforms = { edge = { 0, 0, 1, 1 }, cut = { 0, 0, 0, 0 }, middle = { 0, 0, 0, 0 }, wind = { 0, 0, 0, 1 } },
	} })
end

-- The settings on the hull itself for design `d`.
local function hull_settings(d, plan)
	local first = plan.boxes[1]
	local settings = {
		collider = "box", collider_size = { first.w, first.h, first.d }, collider_offset = { first.x, first.y, first.z },
		body = "dynamic", centre_of_mass = { 0, plan.balance, 0 }, vehicle = "boat",
		hull_drag = plan.drag, hull_keel = plan.keel, hull_flood_rate = 0, hull_sealed = d.top == "sealed",
		engine_power = if d.motor == "none" then 0.1 else math.max(d.power, 0.1),
	}
	-- The engine takes a mass up to 1,000 tonnes, and a ship's as how dense
	-- its hull is.
	if plan.weights[1] <= 1000000 then
		settings.mass = plan.weights[1]
	else
		settings.density = plan.weights[1] / (first.w * first.h * first.d)
	end
	if plan.planing > 0 then
		settings.hull_planing_speed = math.clamp(plan.planing, 0.5, 100)
	end
	return settings
end

-- Every part under the hull.
local function parts(w, d, plan, id, name)
	local under = { object = id }
	local function part(part_id, settings)
		w:object(id .. "-" .. part_id, part_name(name, part_id), under)
		w:set(id .. "-" .. part_id, settings)
	end
	local first = plan.boxes[1]
	-- Until Play the hull stands as a plain block in her paint; the game
	-- draws her as she starts.
	part("look", { shape = "box", scale = { first.w, first.h, first.d }, position = { first.x, first.y, first.z }, colour = d.paint, material = { material = HULL_LOOK } })
	for i, box in plan.boxes do
		if i > 1 then
			part(box.name, {
				shape = "box", scale = { box.w, box.h, box.d }, position = { box.x, box.y, box.z }, collider = "box", body = "part",
				mass = plan.weights[i], colour = if box.name == "top" then d.stripe else d.paint, material = { material = HULL_LOOK },
			})
		end
	end
	-- Each spar and sail stands a hair wider than the last, so no two of
	-- their blocks flicker through one another.
	for i, piece in Shapes.rig(d) do
		local low, high = Shapes.bounds(piece.mesh)
		local lean = math.rad(piece.lean)
		local x, y, z = (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2
		part(piece.name, {
			shape = "box", scale = { math.max(high[1] - low[1], 0.04) + i * 0.005, math.max(high[2] - low[2], 0.04), math.max(high[3] - low[3], 0.04) },
			position = { piece.at[1] + x, piece.at[2] + y * math.cos(lean) - z * math.sin(lean), piece.at[3] + y * math.sin(lean) + z * math.cos(lean) },
			rotation = { piece.lean, 0, 0 }, colour = if piece.sail then d.cloth else "#a9793f",
			material = { material = if piece.sail then SAIL_LOOK else HULL_LOOK },
		})
	end
	for i, prop in plan.props do
		part(if #plan.props == 1 then "prop" else "prop" .. i, {
			vehicle = "propeller", position = { prop.x, prop.y, prop.z }, propeller_power = prop.power, propeller_thrust = prop.thrust,
			propeller_radius = prop.radius, propeller_steer = prop.steer, propeller_reverse = prop.reverse,
		})
	end
	if plan.rudder then
		part("rudder", { vehicle = "rudder", position = { plan.rudder.x, plan.rudder.y, plan.rudder.z }, fin_area = plan.rudder.area })
	end
	local list = plan.list
	part("keel", {
		body = "dynamic", collider = "box", collider_size = { list.size, list.size, list.size }, sensor = true, mass = list.mass,
		position = { list.x, list.y, list.z }, joint = "fixed", joint_to = { object = id },
	})
	-- The nearest seat in reach is the one a player gets, so a crew seat's
	-- reach is shorter: from a jetty it is the helm unless they stand right
	-- by a crew seat, or the helm is taken.
	for _, seat in plan.seats do
		local settings = {
			seat = if seat.helm then "driver" else "passenger", position = { seat.x, seat.y, seat.z }, seat_exit = seat.out,
			seat_reach = if seat.helm then math.clamp(d.beam * 0.5 + 1.6, 2.5, 8) else math.clamp(d.beam * 0.5 + 0.4, 1.8, 6.8),
			seat_camera_distance = Plan.view(d),
		}
		if seat.inside then
			settings.seat_hide = true
		end
		part(seat.name, settings)
	end
end

-- Where to put design `d` so she floats: the height of her middle over
-- the water's.
function yard.height(d)
	return -Hulls.facts(d, 0).middle
end

-- Builds a new boat: `at` is { x, y, z } with y the water's level, `yaw`
-- the way her bow points in degrees from north, `boat` the Boat
-- behaviour's settings beside her design, and `hull` the Hull's.
function yard.build(w, d, id, name, parent, at, yaw, boat, hull)
	local plan = Plan.of(d, Hulls)
	w:object(id, name, parent)
	w:set(id, hull_settings(d, plan))
	w:set(id, { position = { at[1], at[2] + yard.height(d), at[3] }, rotation = { 0, -yaw, 0 } })
	table.insert(w.edits, { edit = "attach_state", object = id, component = "car" })
	table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "boat", kind = kit.BOAT })
	table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "hull", kind = kit.HULL })
	local given = { design = Hulls.write(d) }
	for k, v in boat do
		given[k] = v
	end
	w:give(id, "boat", given)
	w:give(id, "hull", hull)
	parts(w, d, plan, id, name)
	return plan
end

-- Makes the boat `id` over again to design `d`, where it lies: the yard's
-- own parts go, a person's own stay where they are on her.
function yard.refit(w, d, id, name, behaviour, settings)
	local plan = Plan.of(d, Hulls)
	local old, hung = aboard(id)
	for _, one in hung do
		-- What hung on a part that goes hangs on the boat from now on.
		table.insert(w.edits, { edit = "reparent_objects", objects = { one.id }, parent = { object = id } })
		w:set(one.id, { position = one.position, rotation = one.rotation, scale = one.scale })
	end
	if #old > 0 then
		table.insert(w.edits, { edit = "delete_objects", objects = old })
	end
	for _, key in { "mass", "density", "hull_planing_speed" } do
		table.insert(w.edits, { edit = "set_setting", target = { on = "object", object = id, key = key } })
	end
	w:set(id, hull_settings(d, plan))
	local given = { design = Hulls.write(d) }
	for k, v in settings do
		given[k] = v
	end
	w:give(id, behaviour, given)
	parts(w, d, plan, id, name)
	return plan
end

-- A shared state as the game's own file writes it, as an edit declares it.
local TAGS = { choice = "text" }
local function declaration(written)
	local out = { label = written.label, fields = {} }
	for name, field in written.fields or {} do
		out.fields[name] = {
			label = field.label,
			kind = { kind = field.type, min = field.min, max = field.max, step = field.step, max_chars = field.max_chars, options = field.options },
			default = { [TAGS[field.type] or field.type] = field.default },
		}
	end
	return out
end

-- The `car` state a boat floods by, declared once for the game, or with
-- what it lacks added. `written` is the game's own, when it has one.
function yard.car(w, written)
	if w.car then
		return
	end
	w.car = true
	local component = if written then declaration(written) else { label = "Boat afloat", fields = {} }
	local short = written == nil
	for name, field in CAR_FIELDS do
		if not component.fields[name] then
			component.fields[name] = { label = field[1], kind = field[2], default = field[3] }
			short = true
		end
	end
	if short then
		table.insert(w.edits, { edit = if written then "alter_state" else "declare_state", component = "car", declaration = component })
	end
end

return yard
