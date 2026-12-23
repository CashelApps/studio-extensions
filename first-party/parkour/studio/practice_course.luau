-- The practice-course tool: a course beside a character with one place for
-- each move it has, sized by that character's own numbers, so every gap can
-- be made and none can be walked round. It stands in one object, so moving
-- or deleting that one moves or deletes it all.
local kit = require("./shared")
local build = require("./build")
local Trace = require("./trace")
local Moves = kit.Moves

-- How far a strip as wide as the course can be looked along from `at`, the
-- way `yaw` faces, before anything stands in it, up to `long`.
local function clear_for(at, yaw, long, wide, size, skip)
	local turn = math.rad(yaw)
	local ax, az = -math.sin(turn), -math.cos(turn)
	local far = long
	for _, up in { 1, 0.3, 2.2, 4, 6 } do
		for _, side in { 0, -0.5, 0.5, -0.25, 0.25 } do
			local met = studio.cast_ray({
				from = { x = at[1] - az * wide * side, y = at[2] + up * size, z = at[3] + ax * wide * side },
				toward = { x = ax, y = 0, z = az },
				reach = far,
				skip = skip,
			})
			if met.hit then
				far = math.max(0, met.distance)
				if far < 1 then
					return 0
				end
			end
		end
	end
	return far
end

-- Which ways the course is tried, from the character's own, and how far to
-- its side, in the order a person would look for it.
local WAYS = { 0, 90, -90, 180 }
local SIDES = { 0, 8, -8, 16, -16, 28, -28, 44, -44 }

-- The nearest place with room for it, or the roomiest.
local function room_for(object, foot, yaw, long, wide, size)
	local best, place, turned, off = -1, nil, yaw, 0
	for _, side in SIDES do
		for _, way in WAYS do
			local turn = math.rad(yaw + way)
			local ax, az = -math.sin(turn), -math.cos(turn)
			local at = {
				object.position[1] + ax * 4 * size - az * side * size,
				object.position[2] - foot,
				object.position[3] + az * 4 * size + ax * side * size,
			}
			local far = clear_for(at, yaw + way, long, wide, size, { object.id })
			if far > best + 1 then
				best, place, turned, off = far, at, yaw + way, math.max(math.abs(way), side ~= 0 and 45 or 0)
			end
			if far >= long then
				return place, turned, nil, off
			end
		end
	end
	return place, turned, best, off
end

function run(input)
	local args = input.arguments or {}
	if (kit.game().space or "2d") ~= "3d" then
		error("A practice course is for 3D games: this one is flat.", 0)
	end
	local object, walker = kit.character(input)
	if not object then
		error("The game has no character yet: add one first, so the course can be sized for it.", 0)
	end
	local runner = kit.on(object.id, kit.RUNNER)
	if not runner then
		error(`{object.name} has no parkour yet: use give_parkour first, so the course has moves to be made for.`, 0)
	end
	local me = kit.me(object, walker)
	local t = kit.tuned(object, walker, runner.settings, me)
	local reach = Moves.reaches(t)
	local s, scene = t.size, kit.scene_of(object)
	local tall, foot = kit.size(object)
	local yaw = tonumber(args.facing) or object.rotation[2] or 0
	-- Set below, once it is known how much room it takes.
	local at, facing = { 0, 0, 0 }, { 0, yaw, 0 }

	studio.take_own_parts({})
	local edits = {}
	local root = kit.new_id("parkour-course")
	table.insert(edits, { edit = "create_object", object = root, name = "Parkour course", parent = { scene = scene } })
	table.insert(edits, kit.set(root, "shape", { text = "none" }))
	table.insert(edits, kit.set(root, "body", { text = "none" }))
	table.insert(edits, kit.set(root, "position", { vector3 = at }))
	table.insert(edits, kit.set(root, "rotation", { vector3 = facing }))
	local held = { object = root }
	local C = build.COLOURS

	-- Everything below is in the course's own metres: `f` along it from its
	-- start, `x` to the right, `y` up from its floor.
	local wide = 4 * s
	local count = 0
	local function box(name, x, y, f, sx, sy, sf, colour, more)
		count += 1
		local id = `{root}-{count}`
		return build.shape(edits, held, id, name, "box", { x, y + sy / 2, -(f + sf / 2) }, { sx, sy, sf }, colour, more)
	end
	local stations = {}
	local function station(move, f, words)
		table.insert(stations, { move = move, along = math.floor(f * 100 + 0.5) / 100, words = words })
	end

	local apart = math.max(6 * s, t.run)
	local f = apart * 0.8

	if t.vault then
		local heights, depths = { 0.5, 0.72, 0.94 }, { 0.3, 0.55, 0.45 }
		for i, share in heights do
			local high = t.vault_height * share
			box(`Vault {i}`, 0, 0, f, wide, high, t.vault_depth * depths[i], C.vault)
			f += apart + t.vault_depth * depths[i]
		end
		station("vault", apart * 0.8, `three blocks up to {kit.figure(t.vault_height * 0.94)} m high: run at them`)
	end
	if t.slide then
		local clear, thick = tall * 0.6 + 0.22 * s, 1.5 * s
		station("slide", f, `{kit.figure(clear)} m of room under a beam: crouch while running`)
		box("Slide under", 0, clear, f, wide, thick, 2.6 * s, C.slide)
		box("Slide post", -wide / 2 - 0.15 * s, 0, f, 0.3 * s, clear + thick, 2.6 * s, C.slide)
		box("Slide post", wide / 2 + 0.15 * s, 0, f, 0.3 * s, clear + thick, 2.6 * s, C.slide)
		f += 2.6 * s + apart
	end

	-- Up onto the high part.
	local high = reach.edge_up * 0.8
	local top, up = high, f
	station(if t.wall_run then "wall_climb" else "vault", f,
		if t.wall_run then `a {kit.figure(high)} m wall: run into it and jump` else `a {kit.figure(high)} m step up`)
	local function platform(name, long, y)
		box(name, 0, 0, f, wide, y, long, C.floor)
		f += long
	end
	platform("First platform", 7 * s, top)

	if t.wall_run then
		local gap = math.max(reach.jump_over * 1.25, reach.wall_along * 0.62)
		-- One whose run is short jumps off the wall at the end of it.
		if gap > Trace.past_wall(t, me) - 0.6 * s then
			local far, from = Trace.past_wall(t, me, true)
			gap = math.min(gap, far - 1.2 * s)
			station("wall_run", f, `a {kit.figure(gap, 1)} m gap beside a wall: jump at the wall, run along it and jump off it as the run ends`)
			stations[#stations].jump_off = f + (from or 0)
		else
			station("wall_run", f, `a {kit.figure(gap, 1)} m gap beside a wall: jump at the wall and run along it`)
		end
		box("Wall to run on", wide / 2 - 0.1 * s, math.max(0, top - 1.2 * s), f - 1.5 * s, 0.4 * s, 4.6 * s, gap + 3 * s, C.wall)
		f += gap
		platform("Second platform", 8 * s, top)
	end
	if t.grapple then
		local gap = math.min(reach.grapple * 0.55, 15 * s)
		local swing = t.grapple_way == "swing"
		local over = f + (if swing then gap * 0.5 else gap + 0.6 * s)
		local id = `{root}-hook`
		station("grapple", f, `a {kit.figure(gap, 1)} m gap: look at the yellow point and throw the rope`)
		build.hook(edits, scene, id, "Grapple point", { 0, top + (if swing then 7 else 4.4) * s, -over }, { parent = held })
		f += gap
		-- Room to come down on after the throw, roll out of it and see what
		-- is next.
		local thrown = if swing then 0 else Trace.thrown(t, me, gap, 4.4 * s)
		platform("Third platform", math.max(13 * s, thrown + 1.4 * t.run + 2 * s), top)
	end
	if t.rail then
		local long, down = 15 * s, top * 0.45
		station("rail", f - 1.5 * s, `a {kit.figure(long, 0)} m rail: jump onto it and it carries you`)
		local a = { 0, top + 0.42 * s, -(f - 1.2 * s) }
		local b = { 0, top - down + 0.42 * s, -(f + long) }
		build.line(edits, scene, `{root}-rail`, "Rail", "rail", a, b, { parent = held })
		build.posts(edits, scene, `{root}-rail`, "rail", a, b, function(_, z)
			return if -z < f then top else 0
		end, { parent = held })
		f += long
		top -= down
		platform("Last platform", 10 * s, top)
	end
	if t.zipline then
		local long = 20 * s
		local a = { 0, top + tall + math.min(t.jump * 0.8, 1.2 * s), -(f - 2 * s) }
		local b = { 0, tall + 0.4 * s, -(f + long) }
		station("zipline", f - 2 * s, `a {kit.figure(long, 0)} m zipline down to the ground: jump and it takes hold`)
		build.line(edits, scene, `{root}-zipline`, "Zipline", "zipline", a, b, { parent = held })
		build.posts(edits, scene, `{root}-zipline`, "zipline", a, b, function(_, z)
			return if -z < f then top else 0
		end, { parent = held })
		f += long
	else
		f += 4 * s
	end
	-- Room to run out in at the end, at whatever speed it is reached.
	f += math.max(12 * s, 2 * t.run)
	-- Its own floor, a hand above the ground it stands on.
	box("Course floor", 0, -0.46, -3 * s, wide + 3 * s, 0.5, f + 3 * s, C.floor, {
		set = { colour = { colour = "#8f98a3ff" } },
	})

	local where, blocked, off = nil, nil, 0
	if type(args.at) == "table" and #args.at == 3 then
		where = args.at
	else
		where, facing[2], blocked, off = room_for(object, foot, yaw, f, wide + 3 * s, s)
	end
	at[1], at[2], at[3] = where[1], where[2], where[3]
	studio.apply_game_edits({ edits = edits, reason = `Add a parkour course for {object.name}` })

	local words = {}
	for i, one in stations do
		table.insert(words, `{i}. {one.words}`)
	end
	local side = if args.at then "where you asked" elseif off == 0 then `in front of {object.name}` else `beside {object.name}, where there was room`
	local says = `Added a {kit.figure(f, 0)} m course ({root}) {side}, sized by {object.name}'s own numbers. {table.concat(words, "; ")}.`
	if blocked then
		says ..= ` Something of the level stands in it {kit.figure(blocked, 0)} m along: give at and facing to put it elsewhere.`
	end
	says ..= " Delete that one object to take it all away. After tuning a move, make the course again to fit."
	kit.show({ said_status = "success", said_title = "Added a practice course", said_more = `{#stations} places, {kit.figure(f, 0)} m long, {side}.` })
	return { object = root, long = f, high = high, climb_at = up, stations = stations, says = says }
end
