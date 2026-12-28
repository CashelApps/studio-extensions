-- What a game needs before anyone can go to sea in it: its controls, a
-- Crew on each of its players, and water to float on. Each function writes
-- only what is missing, so a press can always call them.

local kit = require("./shared")
local place = require("./place")
local Hulls = require("game/hulls")
local Plan = require("game/plan")
local Sea = require("game/sea")

local harbour = {}

-- Controls ------------------------------------------------------------------

-- What a helm answers to. The four ways share their keys with walking, as a
-- person does one or the other; the rest take the first of `keys` and of
-- `pads` that nothing else in the game uses.
local WAYS = {
	{ "forward", "Forward, or ahead", { "key:w", "key:arrow_up", "pad:left_stick_up" } },
	{ "back", "Back, or astern", { "key:s", "key:arrow_down", "pad:left_stick_down" } },
	{ "left", "Left, or to port", { "key:a", "key:arrow_left", "pad:left_stick_left" } },
	{ "right", "Right, or to starboard", { "key:d", "key:arrow_right", "pad:left_stick_right" } },
}
local PRESSES = {
	{ action = "enter", label = "Get aboard, or step ashore", keys = { "e", "f", "g", "r", "x", "h" }, pads = { "west", "north", "up", "right_bumper" } },
	{ action = "boat_work", label = "Mend holes and bail", keys = { "f", "r", "g", "b", "h", "v" }, pads = { "north", "left_bumper", "right", "down" } },
}
local SHEETS = {
	{ action = "sheet_in", label = "Pull the sails in", keys = { "q", "z", "j", "u" }, pads = { "right_bumper", "right" } },
	{ action = "sheet_out", label = "Let the sails out", keys = { "c", "k", "o", "l" }, pads = { "left_bumper", "left" } },
}

-- Adds the controls the game lacks and answers how each boat control is
-- pressed, by action. `hands` adds the sheets of a boat trimmed by hand.
function harbour.controls(w, hands)
	local inputs = kit.main().inputs or {}
	local used, says = {}, {}
	for _, input in inputs do
		for _, binding in input.bindings or {} do
			used[binding] = true
		end
	end
	local function bind(action, label, bindings)
		if #bindings > 0 then
			table.insert(w.edits, { edit = "set_input", action = action, definition = { label = label, bindings = bindings } })
			table.insert(w.added, label)
		end
	end
	for _, way in WAYS do
		if not inputs[way[1]] then
			bind(way[1], way[2], way[3])
		end
	end
	local function press(one)
		local has = inputs[one.action]
		if has then
			says[one.action] = harbour.key(has.bindings or {})
			return
		end
		local bindings = {}
		for _, set in { { "key:", one.keys }, { "pad:", one.pads } } do
			for _, name in set[2] do
				if not used[set[1] .. name] then
					used[set[1] .. name] = true
					table.insert(bindings, set[1] .. name)
					break
				end
			end
		end
		if #bindings == 0 then
			bindings = { "key:" .. one.keys[1] }
		end
		bind(one.action, one.label, bindings)
		says[one.action] = harbour.key(bindings)
	end
	for _, one in PRESSES do
		press(one)
	end
	for _, one in SHEETS do
		if hands then
			press(one)
		end
	end
	return says
end

-- The key a control is pressed with, as its keycap reads: "E".
function harbour.key(bindings)
	for _, binding in bindings do
		local key = string.match(binding, "^key:(.+)$")
		if key then
			return string.upper((string.gsub(key, "_", " ")))
		end
	end
	return if bindings[1] then (string.gsub(string.gsub(bindings[1], ":", " "), "_", " ")) else "its control"
end

-- Players -------------------------------------------------------------------

-- The objects people play as.
function harbour.players()
	local out = {}
	for _, object in kit.query({ "player" }, { "player" }) do
		local seat = object.fields.player
		if seat and (seat.int or seat.number or 0) > 0 then
			table.insert(out, object)
		end
	end
	return out
end

local function wearing(kind)
	local out = {}
	for _, found in kit.find({ behaviour = kind }) do
		out[found.id] = true
	end
	return out
end

-- Players who lack the behaviour of `kind`.
function harbour.without(kind)
	local has, out = wearing(kind), {}
	for _, player in harbour.players() do
		if not has[player.id] then
			table.insert(out, player)
		end
	end
	return out
end

-- Gives every player a Crew, and with `racing` a Racer.
function harbour.crew(w, racing)
	local given = harbour.without(kit.CREW)
	for _, player in given do
		table.insert(w.edits, { edit = "attach_behaviour", object = player.id, behaviour = "boats_crew", kind = kit.CREW })
	end
	if racing then
		for _, player in harbour.without(kit.RACER) do
			table.insert(w.edits, { edit = "attach_behaviour", object = player.id, behaviour = "boats_racer", kind = kit.RACER })
		end
	end
	return given
end

-- Which way a boat points, in degrees from north, from her turn as the game
-- writes it.
function harbour.heading(rotation)
	local turn = rotation[2]
	if math.abs(rotation[1]) > 90 then
		turn = 180 - turn
	end
	return (-turn) % 360
end

-- The players standing on a boat of design `d` that lies at `at`.
function harbour.aboard(d, at, heading)
	local out = {}
	local turn = math.rad(heading)
	for _, player in harbour.players() do
		if player.parent.kind == "scene" then
			local dx, dz = player.position[1] - at[1], player.position[3] - at[3]
			local across, along = dx * math.cos(turn) + dz * math.sin(turn), -dx * math.sin(turn) + dz * math.cos(turn)
			local up = player.position[2] - at[2]
			if math.abs(across) < d.beam / 2 + 0.6 and math.abs(along) < d.length / 2 + 0.6 and up > -d.depth and up < d.depth + 6 then
				table.insert(out, player)
			end
		end
	end
	return out
end

-- Stands those players (`{ id, scale }`) on her deck by her open seats, now
-- that she lies at `at`.
function harbour.stand(w, d, at, heading, players)
	if #players == 0 then
		return
	end
	local spots = {}
	for _, seat in Plan.of(d, Hulls).seats do
		if not seat.inside then
			table.insert(spots, seat)
		end
	end
	if #spots == 0 then
		spots = { { x = 0, y = d.depth / 2, z = d.length * 0.36 } }
	end
	local turn = math.rad(heading)
	for i, player in players do
		local spot = spots[(i - 1) % #spots + 1]
		w:set(player.id, {
			position = {
				at[1] + spot.x * math.cos(turn) - spot.z * math.sin(turn),
				at[2] + spot.y + math.max(math.abs(player.scale[2]), 1.8) / 2 - 0.6,
				at[3] + spot.x * math.sin(turn) + spot.z * math.cos(turn),
			},
		})
	end
end

-- Boats to come -------------------------------------------------------------

-- The most words a Boats to come holds.
local MOST_WORDS = 4000

-- The designs a scene's Boats to come name, for the boats its scripts add as
-- it plays: the list, and the object and behaviour that hold it, or nil.
function harbour.expected(scene)
	for _, found in kit.find({ behaviour = kit.TO_COME }) do
		if not scene or not found.scene or found.scene == scene then
			local behaviour, settings = kit.behaviour(kit.object(found), kit.TO_COME)
			if behaviour then
				return Hulls.list(settings.designs or ""), found.id, behaviour
			end
		end
	end
	return {}, nil, nil
end

-- Adds `designs` to them, on the scene's widest water when it has no list
-- yet, and takes out `gone`, which no template has any more. False when
-- there is no water to put it on or the list has no room.
function harbour.expect(w, waters, scene, designs, gone)
	local list, holder, behaviour = harbour.expected(scene)
	local out, has = {}, {}
	for _, set in { list, designs } do
		for _, design in set do
			if design ~= gone and not has[design] then
				has[design] = true
				table.insert(out, design)
			end
		end
	end
	local words = table.concat(out, "; ")
	if #words > MOST_WORDS then
		return false
	elseif not holder then
		local water = place.widest(waters, scene)
		if not water then
			return false
		end
		holder, behaviour = water.id, "boats_to_come"
		table.insert(w.edits, { edit = "attach_behaviour", object = holder, behaviour = behaviour, kind = kit.TO_COME })
	end
	w:give(holder, behaviour, { designs = words })
	return true
end

-- Wind and water ------------------------------------------------------------

-- Which way the wind comes from as the game starts, in degrees, and its
-- force when the game's weather says.
function harbour.wind_from()
	local _, _, settings = kit.weather()
	if settings then
		local plan = Sea.read_plan(settings.plan or "")
		local first = plan and plan.steps[1]
		return first and first.from or settings.from or 270, first and first.force
	end
	for _, world in kit.query({ "world" }, { "global_wind" }) do
		local wind = world.fields.global_wind
		local v = wind and (wind.vector3 or wind.vector)
		if v and (v[1] ~= 0 or v[3] ~= 0) then
			local speed, from = Sea.from_vector(v[1], v[3])
			return from, Sea.force_of(speed)
		end
	end
	return 270, nil
end

-- Has a steady wind of `force` blow from `from` on a try-out's copy of the
-- game: its weather plan's, or a plan of the try-out's own on its water.
function harbour.blow(w, force, from)
	local id, behaviour = kit.weather()
	if not id then
		id, behaviour = place.widest(kit.waters()).id, "boats_weather"
		table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = behaviour, kind = kit.WEATHER })
	end
	w:give(id, behaviour, { plan = `{force} 3600 from {math.floor(from + 0.5) % 360}`, from = from, gusty = 0 })
end

-- Gives a try-out's copy of the game the wind, sea and sky of one moment of
-- a weather plan (Sea.now's) from its first tick, as the weather behaviour
-- would have brought them in by then. `waves` is the page's share of the
-- open sea's.
function harbour.sky(w, now, waves, changes)
	local wx, wz = Sea.vector(now.wind, now.from)
	local set = { global_wind = { math.clamp(wx, -100, 100), 0, math.clamp(wz, -100, 100) } }
	if changes then
		set.cloud_coverage, set.rain, set.ground_wetness = now.cloud, now.rain, math.clamp(now.rain * 1.4, 0, 1)
		set.fog_density = Sea.fog(now.clear)
	end
	for _, world in kit.query({ "world" }, {}) do
		w:set(world.id, set)
	end
	if waves > 0 then
		local height = math.clamp(now.waves * waves, 0, 20)
		for _, water in kit.waters() do
			w:set(water.id, { water_wave_size = height, water_wave_speed = 60 / math.max(3.6 * math.sqrt(math.max(height, 0.05)), 1.6), water_foam = math.clamp(0.15 + now.force / 9, 0, 1) })
		end
	end
end

-- One moment of a flooding (Dock.flooding's) in the words a hull starts from,
-- for a try-out to go on from there.
function harbour.hurt(ship, run, frame)
	local words = {}
	for i = 1, ship.holds do
		local water = math.clamp(frame.holds[i] or 0, 0, 1) * 100
		local holed = i == run.hold and run.area > 0
		if holed or water > 0.05 then
			table.insert(words, `hold {i}`)
			if holed then
				table.insert(words, string.format("hole %.1f, high %.2f", run.area * 10000, run.high))
			end
			if water > 0.05 then
				table.insert(words, string.format("water %.1f", water))
			end
		end
	end
	return table.concat(words, ", ")
end

-- The game itself -------------------------------------------------------------

-- Refuses a game no boat can float in, and otherwise makes sure it has the
-- plugin's game parts. A try-out can't take them, so there it says so.
function harbour.parts(trial)
	if kit.space() ~= "3d" then
		error("Boats float in 3D games, and this one is 2D.", 0)
	end
	if trial then
		if not kit.has_parts() then
			error(kit.NO_PARTS, 0)
		end
	else
		studio.take_own_parts({})
	end
end

-- The scene a new thing goes in: the players', else the water's, else the
-- game's first.
function harbour.scene(waters)
	for _, player in harbour.players() do
		if player.parent.kind == "scene" then
			return player.parent.id
		end
	end
	for _, water in waters or {} do
		if water.scene then
			return water.scene
		end
	end
	return studio.read_game({}).scenes[1].id
end

-- How many degrees the game's camera sees from top to bottom in the scene it
-- starts in, which the Dockyard's live views look through.
function harbour.lens()
	local first = kit.start_scene()
	for _, camera in kit.query({ "camera" }, { "camera", "fov" }) do
		local on, fov = camera.fields.camera, camera.fields.fov
		if on and on.bool and (camera.parent.kind ~= "scene" or camera.parent.id == first.id) then
			return fov and (fov.number or fov.int) or 60
		end
	end
	return 60
end

-- Stops a live view whose water is in another scene than the one it shows:
-- it would be a picture of something else with her marks on it. A `scene`
-- nobody knows is taken to be the right one.
function harbour.in_view(scene)
	local first = kit.start_scene()
	if scene and scene ~= first.id then
		local name = scene
		for _, one in studio.read_game({}).scenes do
			if one.id == scene then
				name = one.name or scene
			end
		end
		error(`This view shows {first.name or first.id}, the scene the game starts in, and the water is in {name}. The buttons beside it still work there.`, 0)
	end
end

-- A sea for a game with none, a metre under the feet of whoever plays, so
-- land stays dry. Answers it as `kit.waters` lists one.
function harbour.sea(w, level)
	local scene = harbour.scene({})
	if not level then
		local start = place.start()
		level = if start then math.floor((start.y - start.high / 2 - 1) * 10 + 0.5) / 10 else 0
	end
	local taken = {}
	for _, line in kit.lines({ name = "sea" }) do
		taken[kit.line(line).id] = true
	end
	local id = kit.free(taken, "sea")
	w:object(id, "Sea", { scene = scene })
	w:set(id, { shape = "plane", position = { 0, level, 0 }, scale = { 4000, 1, 4000 }, water = "ocean" })
	return { id = id, name = "Sea", kind = "ocean", x = 0, level = level, z = 0, half_x = 2000, half_z = 2000, turn = 0, scene = scene, new = true }
end

return harbour
