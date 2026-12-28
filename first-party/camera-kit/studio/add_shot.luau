-- The add_camera_shot tool: makes one camera shot from a preset, with the
-- camera director on the game's camera when the game has none yet, as one
-- change that one Undo takes back. The popup's Add shot button and the
-- assistant both run it.

local kit = require("./shared")

-- Each preset's shot settings, for a 3D game, then for a 2D one, where
-- only where the camera sits counts.
local PRESETS = {
	follow = {
		label = "Follow",
		three = { follow = "follow", offset = { 0, 4, 9 }, look_offset = { 0, 1, 0 }, lag = 0.25 },
		two = { follow = "follow", offset = { 0, 1, 0 }, lag = 0.2 },
	},
	behind = {
		label = "Behind",
		three = {
			follow = "follow",
			offset = { 0, 2.2, 5 },
			offset_turns = true,
			look_offset = { 0, 1.4, 0 },
			lag = 0.15,
			turn_lag = 0.1,
		},
		two = { follow = "follow", offset = { 0, 1, 0 }, lag = 0.2 },
	},
	side_scroller = {
		label = "Side-scroller",
		three = {
			follow = "framed",
			offset = { 0, 2, 14 },
			look_offset = { 0, 1, 0 },
			dead_zone = { 2, 1.5, 100 },
			lead = 0.3,
			lag = 0.2,
		},
		two = { follow = "framed", offset = { 0, 1, 0 }, dead_zone = { 2, 1.5, 0 }, lead = 0.3, lag = 0.2 },
	},
	top_down = {
		label = "Top-down",
		three = { follow = "follow", offset = { 0, 16, 6 }, look_offset = { 0, 0, 0 }, lag = 0.2 },
		two = { follow = "follow", offset = { 0, 0, 0 }, lag = 0.15 },
	},
	isometric = {
		label = "Isometric",
		three = {
			follow = "follow",
			offset = { 12, 12, 12 },
			look_offset = { 0, 0.5, 0 },
			field_of_view = 30,
			lag = 0.3,
		},
		two = { follow = "follow", offset = { 0, 0, 0 }, lag = 0.25 },
	},
	group = {
		label = "Group",
		three = { follow = "group", offset = { 0, 6, 10 }, look_offset = { 0, 0.5, 0 }, padding = 2, lag = 0.4 },
		two = { follow = "group", offset = { 0, 0, 0 }, lag = 0.3 },
	},
	rail = {
		label = "Rail",
		three = { follow = "rail", look_offset = { 0, 1, 0 }, lag = 0.3 },
		two = { follow = "rail", lag = 0.3 },
	},
	room = {
		label = "Room",
		priority = 20,
		blend = 0.8,
		three = { follow = "stay", look_offset = { 0, 1, 0 }, turn_lag = 0.2 },
		two = { follow = "stay" },
	},
	cutscene = {
		label = "Cutscene",
		priority = 100,
		blend = 1.5,
		off = true,
		three = { follow = "stay", look_offset = { 0, 1.2, 0 }, turn_lag = 0.3 },
		two = { follow = "stay" },
	},
}

local ORDER = { "follow", "behind", "side_scroller", "top_down", "isometric", "group", "rail", "room", "cutscene" }

local EASES = { ease_in_out = true, linear = true, ease_in = true, ease_out = true, overshoot = true, cut = true }

local function value(v)
	if type(v) == "boolean" then
		return { bool = v }
	elseif type(v) == "table" then
		return { vector3 = v }
	elseif type(v) == "string" then
		return { text = v }
	elseif math.floor(v) == v and math.abs(v) < 1e9 then
		return { int = v }
	end
	return { number = v }
end

-- Numbers kept as whole numbers by the shot's declaration.
local WHOLE = { priority = true, player = true }

local function setting(id, key, v)
	local given = value(v)
	if not WHOLE[key] and given.int then
		given = { number = v }
	end
	return {
		edit = "set_setting",
		target = { on = "behaviour", object = id, behaviour = "shot", key = key },
		value = given,
	}
end

local function place(id, p, flat)
	local v
	if flat then
		v = { vector = { p[1], p[2] } }
	else
		v = { vector3 = p }
	end
	return { edit = "set_setting", target = { on = "object", object = id, key = "position" }, value = v }
end

local function plus(a, b)
	return { a[1] + b[1], a[2] + b[2], a[3] + b[3] }
end

local function middle(found)
	local sum, n = { 0, 0, 0 }, 0
	for _, f in found do
		if f.position then
			sum = plus(sum, f.position)
			n += 1
		end
	end
	if n == 0 then
		return { 0, 0, 0 }
	end
	return { sum[1] / n, sum[2] / n, sum[3] / n }
end

local function free_id(taken, stem)
	if not taken[stem] then
		return stem
	end
	local n = 2
	while taken[stem .. "-" .. n] do
		n += 1
	end
	return stem .. "-" .. n
end

local function room_size(size)
	if size == nil then
		return { 10, 6, 10 }
	end
	if type(size) ~= "table" or #size ~= 3 then
		error("Give the room's zone_size as [width, height, depth] in metres.", 0)
	end
	for i = 1, 3 do
		local side = size[i]
		if type(side) ~= "number" or side ~= side or side < 0 or side > 100000 then
			error("Each room size must be from 0 to 100000 metres.", 0)
		end
	end
	return size
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local kind = args.kind or "follow"
	local preset = PRESETS[kind]
	if not preset then
		error("kind is one of " .. table.concat(ORDER, ", ") .. ", not " .. tostring(kind), 0)
	end
	local rail = {}
	if kind == "rail" and args.rail ~= nil then
		rail = kit.words(args.rail)
		if not kit.has_span(rail) then
			error("Give at least two different rail object ids in order, or leave rail out to create two posts.", 0)
		end
	end
	local size = kind == "room" and room_size(args.zone_size)
	if not kit.has_parts() then
		error(kit.NO_PARTS, 0)
	end
	local flat = kit.space() ~= "3d"
	local settings = {}
	for k, v in (flat and preset.two or preset.three) do
		settings[k] = v
	end

	-- Every object the shot might name, by id.
	local known = {}
	local function know(list)
		for _, f in list do
			known[f.id] = f
		end
		return list
	end
	local players = know(kit.where("player > 0"))
	local cameras = know(kit.where("camera = true"))
	local directors = know(kit.carrying(kit.DIRECTOR))
	local shots = kit.shots()
	local taken = {}
	for _, s in shots do
		taken[s.id] = true
	end
	for id in known do
		taken[id] = true
	end
	local function look_up(id)
		if known[id] then
			return known[id]
		end
		for _, line in kit.lines({ name = id, fields = { "position" } }) do
			local f = kit.line(line)
			if f.id == id then
				known[id] = f
				return f
			end
		end
		return nil
	end

	-- What it follows: the targets given, the object chosen, or the players.
	local targets = kit.words(args.targets)
	local chosen = handed.object
	local camera_ids = {}
	for _, c in cameras do
		camera_ids[c.id] = true
	end
	if #targets == 0 and chosen and not camera_ids[chosen] and kind ~= "room" then
		targets = { chosen }
	end
	if #targets == 0 then
		if kind == "group" then
			for _, p in players do
				table.insert(targets, p.id)
			end
		elseif players[1] then
			targets = { players[1].id }
		end
	end
	if #targets == 0 then
		error("Choose the object the shot should follow, or name it in targets: this game has no player yet.", 0)
	end
	local found = {}
	for _, id in targets do
		local f = look_up(id)
		if not f then
			error("The game has no object " .. id .. " for the shot to follow.", 0)
		end
		table.insert(found, f)
	end
	settings.targets = table.concat(targets, " ")
	local mid = middle(found)
	local scene = found[1].scene or (cameras[1] and cameras[1].scene)
	if not scene then
		local first = studio.read_game({}).scenes
		scene = first and first[1] and first[1].id
	end
	if not scene then
		error("The game has no scene yet: make one first.", 0)
	end

	-- The person's own numbers, when the popup's "Set it myself" is on or
	-- the assistant gives them.
	local priority = preset.priority or 10
	local blend = preset.blend or 1
	if args.custom ~= false then
		if args.priority ~= nil then
			priority = math.floor(args.priority)
		end
		if args.blend ~= nil then
			blend = args.blend
		end
		if args.lag ~= nil then
			settings.lag = args.lag
		end
		if args.ease ~= nil then
			if not EASES[args.ease] then
				error("ease is ease_in_out, linear, ease_in, ease_out, overshoot or cut, not " .. tostring(args.ease), 0)
			end
			settings.ease = args.ease
		end
	end
	settings.priority = priority
	settings.blend = blend
	if args.player ~= nil then
		settings.player = math.floor(args.player)
	end

	local id = free_id(taken, args.id or ("camera-shot-" .. string.gsub(kind, "_", "-")))
	taken[id] = true
	local name = args.name or ("Camera shot: " .. preset.label)
	local edits = {
		{ edit = "create_object", object = id, name = name, parent = { scene = scene } },
	}
	local notes = {}

	-- Where a shot that stays sits, and the rail a rail shot rides.
	if kind == "room" then
		local zone = args.zone or chosen
		if not zone or zone == "" then
			error("Choose the room's object (or name it in zone): the shot shows while a target is inside the box round it.", 0)
		end
		local z = look_up(zone)
		if not z then
			error("The game has no object " .. zone .. " for the room.", 0)
		end
		settings.zone = zone
		settings.zone_size = size
		local at = z.position or { 0, 0, 0 }
		if flat then
			table.insert(edits, place(id, at, true))
		else
			table.insert(edits, place(id, plus(at, { 0, size[2] * 0.9, size[3] * 0.6 }), false))
		end
	elseif kind == "cutscene" then
		table.insert(edits, place(id, flat and mid or plus(mid, { 5, 3, 6 }), flat))
		table.insert(notes, "It starts off: turn it on from a script with game.emit(\"camera_on\", game.find(\"" .. id .. "\")) and off with \"camera_off\".")
	elseif kind == "rail" then
		for _, post in rail do
			if not look_up(post) then
				error("The game has no rail object " .. post .. ". Check the object ids or leave rail out to create two posts.", 0)
			end
		end
		if #rail == 0 then
			local a = free_id(taken, id .. "-start")
			taken[a] = true
			local b = free_id(taken, id .. "-end")
			taken[b] = true
			local from = flat and plus(mid, { -10, 2, 0 }) or plus(mid, { -10, 3, 8 })
			local to = flat and plus(mid, { 10, 2, 0 }) or plus(mid, { 10, 3, 8 })
			table.insert(edits, { edit = "create_object", object = a, name = "Rail start", parent = { scene = scene } })
			table.insert(edits, place(a, from, flat))
			table.insert(edits, { edit = "create_object", object = b, name = "Rail end", parent = { scene = scene } })
			table.insert(edits, place(b, to, flat))
			rail = { a, b }
			table.insert(notes, "It rides between " .. a .. " and " .. b .. ": move them to lay its path, or add more ids to its rail setting.")
		end
		settings.rail = table.concat(rail, " ")
	end

	table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = "shot", kind = kit.SHOT })
	local keys = {}
	for k in settings do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		table.insert(edits, setting(id, k, settings[k]))
	end
	if preset.off then
		table.insert(edits, { edit = "attach_state", object = id, component = "camera_shot" })
		table.insert(edits, {
			edit = "set_setting",
			target = { on = "state", object = id, component = "camera_shot", field = "on" },
			value = { bool = false },
		})
	end

	-- The director, on the game's camera, once.
	if #directors == 0 then
		local camera = cameras[1]
		if not camera then
			local cid = free_id(taken, "camera")
			taken[cid] = true
			table.insert(edits, { edit = "create_object", object = cid, name = "Camera", parent = { scene = scene } })
			table.insert(edits, {
				edit = "set_setting",
				target = { on = "object", object = cid, key = "camera" },
				value = { bool = true },
			})
			table.insert(edits, place(cid, flat and mid or plus(mid, { 0, 4, 9 }), flat))
			camera = { id = cid }
			table.insert(notes, "The game had no camera object, so it has one now, " .. cid .. ", carrying the camera director.")
		else
			table.insert(notes, "The camera director now rides on " .. camera.id .. ".")
		end
		table.insert(edits, { edit = "attach_behaviour", object = camera.id, behaviour = "director", kind = kit.DIRECTOR })
		if flat and cameras[1] then
			local object = kit.object(cameras[1])
			if object and kit.behaviour(object, "camera") then
				table.insert(notes, "Its object also carries the built-in 2D camera behaviour, which moves it too: detach that so the shots hold the view.")
			end
		end
	elseif #directors > 1 then
		table.insert(notes, "The game has " .. #directors .. " camera directors; only the first one acts.")
	end

	studio.apply_game_edits({ edits = edits, reason = "Add the " .. string.lower(preset.label) .. " camera shot " .. id })
	local says = "Added the " .. string.lower(preset.label) .. " camera shot " .. id .. ", following " .. settings.targets
		.. ", priority " .. priority .. "."
	if #notes > 0 then
		says ..= " " .. table.concat(notes, " ")
	end
	kit.show({ said = says })
	return says
end
