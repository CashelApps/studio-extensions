-- The give-parkour tool: puts the moves on a character in one change, with
-- the controls they need, a camera that shows speed, and dust and sparks.
-- One Undo takes the whole of it back.
local kit = require("./shared")

-- The controls of a character that has none, as Cashel's own starts have
-- them, and the two the moves add.
local WALKS = {
	forward = { "Forward", { "key:w", "key:arrow_up" } },
	back = { "Back", { "key:s", "key:arrow_down" } },
	left = { "Left", { "key:a", "key:arrow_left" } },
	right = { "Right", { "key:d", "key:arrow_right" } },
	jump = { "Jump", { "key:space", "pad:south" } },
	run = { "Run", { "key:shift_left", "pad:left_trigger" } },
	crouch = { "Crouch", { "key:c", "key:control_left", "pad:east" } },
}
local GRAPPLE = {
	keys = { "key:f", "key:r", "key:t", "key:v", "key:y" },
	pads = { "pad:right_trigger", "pad:right_bumper", "pad:left_bumper", "pad:north" },
}
local DASH = {
	keys = { "key:q", "key:v", "key:x", "key:z", "key:h" },
	pads = { "pad:west", "pad:left_bumper", "pad:right_bumper", "pad:north" },
}

local DUST = {
	name = "Parkour dust",
	enabled = false,
	lifetime = { 0.35, 0.8 },
	speed = { 0.3, 1.3 },
	spread_angle = { 70, 70 },
	emission_direction = "top",
	acceleration = { 0, 0.35, 0 },
	drag = 2.2,
	size = { { 0, 0.12 }, { 0.35, 0.34 }, { 1, 0.6 } },
	transparency = { { 0, 0.35 }, { 0.4, 0.6 }, { 1, 1 } },
	colour = "#d8cdb8ff",
	light_influence = 1,
	rotation = { 0, 360 },
	rot_speed = { -40, 40 },
	velocity_inheritance = 0,
	locked_to_part = false,
}
local SPARKS = {
	name = "Parkour sparks",
	enabled = false,
	lifetime = { 0.18, 0.5 },
	speed = { 2.5, 6 },
	spread_angle = { 26, 26 },
	emission_direction = "back",
	acceleration = { 0, -9.8, 0 },
	drag = 0.4,
	size = { { 0, 0.045 }, { 0.6, 0.03 }, { 1, 0 } },
	transparency = { { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } },
	colour = { { 0, "#fff4c8ff" }, { 0.4, "#ffb347ff" }, { 1, "#ff5a1fff" } },
	light_emission = 1,
	brightness = 4,
	orientation = "velocity_parallel",
	velocity_inheritance = 0,
	locked_to_part = false,
}

-- One key and one button of `from` that nothing in the game uses.
local function free(inputs, from)
	local out = {}
	for _, list in { from.keys, from.pads } do
		local pick = kit.free_key(inputs, list)
		if pick then
			table.insert(out, pick)
		end
	end
	return out
end

-- The cameras that follow the character and could show its speed, as edits.
local function cameras(edits, id, top)
	local set = 0
	for _, kind in { "camera.third_person", "camera.first_person" } do
		for _, camera in kit.carriers(kind, 8) do
			local target = camera.settings.target
			if (target == nil or target == id) and (tonumber(camera.settings.speed_fov) or 0) == 0 then
				table.insert(edits, {
					edit = "configure_behaviour",
					object = camera.id,
					behaviour = camera.behaviour,
					settings = { speed_fov = { number = 14 }, speed_full = { number = math.floor(top * 2.4 + 0.5) } },
				})
				set += 1
			end
		end
	end
	return set
end

-- What people get in and drive goes over by a jump and no other way, unless
-- its maker has said otherwise, as edits. Answers how many it told.
local function mind_cars(edits)
	local seated, told, count = {}, {}, 0
	for _, seat in kit.objects({ settings = { "seat" }, limit = 200 }) do
		seated[seat.parent.id] = seat.parent.kind == "object"
	end
	if next(seated) == nil then
		return 0
	end
	for _, one in kit.carriers(kit.SURFACE) do
		told[one.id] = true
	end
	for _, car in kit.objects({ settings = { "vehicle", "body" }, limit = 200 }) do
		if seated[car.id] and not told[car.id] and count < 100 then
			kit.behave(edits, car.id, kit.SURFACE, "parkour-surface", { vault = { text = "jump" } })
			count += 1
		end
	end
	return count
end

-- An object that throws one kind of particle when the looks ask. It has no
-- shape, so nothing of it is seen; hiding it would stop its particles too.
local function thrower(edits, scene, id, definition)
	if not kit.exists(id) then
		table.insert(edits, { edit = "set_particle_emitter", emitter = id, definition = definition })
		table.insert(edits, { edit = "create_object", object = id, name = definition.name, parent = { scene = scene } })
		table.insert(edits, kit.set(id, "particle_emitter", { particle_emitter = id }))
	end
end

function run(input)
	local args = input.arguments or {}
	local style = kit.given(args.style)
	if style and not kit.has(kit.STYLES, style) then
		error(`There's no {style} style. Pick {kit.join(kit.STYLES)}.`, 0)
	end
	local without = {}
	for _, move in args.without or {} do
		if not kit.has(kit.MOVES, move) then
			error(`There's no {move} move. The moves are {kit.join(kit.MOVES)}.`, 0)
		end
		without[move] = true
	end
	if kit.flat() then
		error("Parkour moves are for 3D games: this one is flat.", 0)
	end
	local object, walker = kit.character(input)
	if not object then
		local asked = kit.given(args.object)
		error(if asked then `The game has no object {asked}.`
			else "The game has no character yet: add one, or choose the object to move, then ask again.", 0)
	end
	local id, inputs = object.id, kit.inputs()
	local scene = kit.scene_of(object)

	studio.take_own_parts({})
	local edits, notes = {}, {}

	-- A body to move and the controls to move it.
	if not walker then
		kit.behave(edits, id, kit.WALK, "move", { crouch_lowers = { bool = true } })
		local player = object.fields and object.fields.player
		if not (player and player.int and player.int > 0) then
			table.insert(edits, kit.set(id, "player", { int = 1 }))
		end
		table.insert(notes, "it can walk, run and jump now")
	end
	local walk = walker and walker.settings or {}
	for action, made in WALKS do
		local own = kit.given(walk[action]) or action
		if own == action and inputs[action] == nil and args.controls ~= false then
			local bindings = {}
			for _, binding in made[2] do
				if kit.free_key(inputs, { binding }) then
					table.insert(bindings, binding)
				end
			end
			if #bindings > 0 then
				table.insert(edits, { edit = "set_input", action = action, definition = { label = made[1], bindings = bindings } })
				inputs[action] = { bindings = bindings }
			end
		end
	end

	-- The moves.
	local runner = kit.on(id, kit.RUNNER)
	local settings, now = {}, table.clone(runner and runner.settings or {})
	if style then
		settings.style, now.style = { text = style }, style
	elseif not runner then
		settings.style, now.style = { text = "arcade" }, "arcade"
	end
	for move in without do
		settings[move], now[move] = { text = "off" }, "off"
	end
	kit.behave(edits, id, kit.RUNNER, "parkour", settings, runner)
	local has = kit.reader(now)
	if walker then
		local suits = {}
		if walk.crouch_lowers ~= true then
			-- A slide goes under what a standing character can't.
			suits.crouch_lowers = { bool = true }
		end
		if walk.climb == true and not runner and has("vault") then
			-- One that pulls itself up onto a ledge, or hangs from it, would
			-- stop at each one it is about to vault. Only the first time, so
			-- a maker who wants both keeps them.
			suits.climb_height, suits.hang = { number = 0 }, { bool = false }
			table.insert(notes, "it vaults and runs up to ledges now instead of pulling itself up or hanging from them, and still climbs ladders and the walls marked for climbing")
		end
		if next(suits) then
			kit.behave(edits, id, kit.WALK, "move", suits, walker)
		end
	end

	-- The controls two of the moves have of their own.
	local keys = {}
	if args.controls ~= false then
		for _, one in { { "grapple", "Grapple", GRAPPLE }, { "dash", "Dash", DASH } } do
			local move, label, from = one[1], one[2], one[3]
			local action = kit.fine(now.fine)[`{move}_key`] or move
			if has(move) then
				if inputs[action] == nil then
					local bindings = free(inputs, from)
					table.insert(edits, { edit = "set_input", action = action, definition = { label = label, bindings = bindings } })
					inputs[action] = { bindings = bindings }
				end
				local first = (inputs[action].bindings or {})[1]
				if first then
					table.insert(keys, `{kit.spoken(first)} {if move == "grapple" then "throws the rope" else "dashes"}`)
				end
			end
		end
	end

	-- How it looks.
	local top = tonumber(walk.run_speed) or 7
	if args.effects ~= false then
		local looks = kit.on(id, kit.LOOKS)
		thrower(edits, scene, "parkour-dust", DUST)
		thrower(edits, scene, "parkour-sparks", SPARKS)
		local look = { dust = { object = "parkour-dust" }, sparks = { object = "parkour-sparks" } }
		if now.style == "realistic" then
			look.streaks, look.marks, look.shake = { bool = false }, { bool = false }, { number = 0.2 }
			look.flips = { text = "never" }
		elseif looks and style then
			look.streaks, look.marks, look.shake = { bool = true }, { bool = true }, { number = 0.35 }
			look.flips = { text = "sometimes" }
		end
		kit.behave(edits, id, kit.LOOKS, "parkour-looks", look, looks)
	end
	if args.camera ~= false and cameras(edits, id, top) > 0 then
		table.insert(notes, "the camera widens with speed")
	end

	-- A player who runs up to a car means to get in: only a jump goes over it.
	if has("vault") and mind_cars(edits) > 0 then
		table.insert(notes, "it goes over a car people drive only when it jumps at it")
	end

	-- A world of short steps gives one script call too little for a sweep.
	local short = kit.short_of_work(scene)
	if short then
		table.insert(edits, kit.set(short.world, "call_share", { int = short.share }))
		table.insert(notes, `one script call may use {short.share}% of a step's script work, so the moves fit in online games at this world's step rate`)
	end

	studio.apply_game_edits({ edits = edits, reason = `Give {object.name} parkour moves` })

	local on, off = {}, {}
	for _, move in kit.MOVES do
		table.insert(if has(move) then on else off, string.lower(kit.MOVE_NAMES[move]))
	end
	local says = `{object.name} ({id}) moves in the {now.style or "arcade"} style now: {kit.join(on)}.`
	if #off > 0 then
		says ..= ` Off: {kit.join(off)}.`
	end
	says ..= " Crouch while running slides, jumping at a wall runs along it, and it vaults what it runs into."
	if #keys > 0 then
		says ..= ` {string.gsub(kit.join(keys), "^%l", string.upper)}.`
	end
	if #notes > 0 then
		says ..= ` Also, {kit.join(notes)}.`
	end
	local round = kit.round(scene)
	if round then
		says ..= ` {round}`
	elseif has("zipline") or has("rail") then
		says ..= " Ziplines and rails need add_line, and map_moves shows where it can go."
	end
	kit.show({ who = id, map_old = "Its moves have changed since this map was drawn." })
	return { object = id, style = now.style or "arcade", moves = on, edits = #edits, says = says }
end
