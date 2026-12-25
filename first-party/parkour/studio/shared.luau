-- What the Parkour tools share: reading the game through the Studio's own
-- questions, the plugin's behaviours on its objects, and the edits that put
-- them there. The numbers come from the game's own rules (`game/moves`), so
-- a tool and a played character always agree.
local Moves = require("game/moves")

local kit = {}
kit.Moves = Moves

kit.PLUGIN = "cashel.parkour"
kit.RUNNER = "cashel.parkour.runner"
kit.LOOKS = "cashel.parkour.looks"
kit.LINE = "cashel.parkour.line"
kit.HOOK = "cashel.parkour.hook"
kit.SURFACE = "cashel.parkour.surface"
kit.PRACTICE = "cashel.parkour.practice"
kit.WALK = "character.move"
kit.PANEL = "parkour"

-- The moves a maker tunes, as the runner's switches name them, in the order
-- the popup shows them.
kit.MOVES = { "slide", "vault", "wall_run", "zipline", "grapple", "rail", "roll", "dash" }
kit.MOVE_NAMES = {
	slide = "Slide",
	vault = "Vault",
	wall_run = "Wall run and climb",
	zipline = "Zipline",
	grapple = "Grapple",
	rail = "Rail grind",
	roll = "Landing roll",
	dash = "Dash",
}
kit.STYLES = { "arcade", "realistic", "cartoon" }

function kit.given(value)
	if type(value) ~= "string" then
		return nil
	end
	value = string.match(value, "^%s*(.-)%s*$")
	return if value ~= "" then value else nil
end

-- A place in the world, given as `{ 1, 2, 3 }` or `{ x = 1, y = 2, z = 3 }`.
function kit.point(value)
	if type(value) ~= "table" then
		return nil
	end
	local x, y, z = value[1] or value.x, value[2] or value.y, value[3] or value.z
	if type(x) == "number" and type(y) == "number" and type(z) == "number" then
		return { x, y, z }
	end
	return nil
end

-- What the person clicked on a stage, in the order they did.
function kit.clicks(args)
	local out = {}
	for _, one in args.pointer and args.pointer.picked or {} do
		local at = type(one) == "table" and kit.point(one.point or one)
		if at then
			table.insert(out, { at = at, normal = kit.point(one.normal), object = kit.given(one.object) })
		end
	end
	return out
end

function kit.has(list, value)
	return table.find(list, value) ~= nil
end

-- "a", "a and b", "a, b and c".
function kit.join(list)
	if #list < 2 then
		return list[1] or ""
	end
	return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- `n` to at most `places` decimals, with no noughts at its end.
function kit.figure(n, places)
	local by = 10 ^ (places or 2)
	local rounded = math.floor(math.abs(n) * by + 0.5) / by
	return tostring(if n < 0 and rounded > 0 then -rounded else rounded)
end

-- Writes `shown` over the popup's values and keeps the rest.
function kit.show(shown)
	local state = studio.read_panel({ part = kit.PANEL })
	for key, value in shown do
		state[key] = value
	end
	studio.write_panel({ part = kit.PANEL, state = state })
end

-- The game's files -------------------------------------------------------

local ESCAPES = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

-- Reads one JSON value of `text` from `at`: the value and where it ends.
-- `null` reads as nil. Raises an error at anything that isn't JSON.
function kit.decode(text, at)
	local value
	local function skip(i)
		return string.find(text, "%S", i) or #text + 1
	end
	local function words(i)
		local out = {}
		i += 1
		while true do
			local j = string.find(text, '["\\]', i)
			if not j then
				error("the file is cut short", 0)
			end
			table.insert(out, string.sub(text, i, j - 1))
			if string.sub(text, j, j) == '"' then
				return table.concat(out), j + 1
			end
			local e = string.sub(text, j + 1, j + 1)
			if e == "u" then
				table.insert(out, utf8.char(tonumber(string.sub(text, j + 2, j + 5), 16) or 63))
				i = j + 6
			else
				table.insert(out, ESCAPES[e] or e)
				i = j + 2
			end
		end
	end
	function value(i)
		i = skip(i)
		local c = string.sub(text, i, i)
		if c == '"' then
			return words(i)
		elseif c == "{" or c == "[" then
			local out, close = {}, if c == "{" then "}" else "]"
			i = skip(i + 1)
			while string.sub(text, i, i) ~= close do
				local key
				if c == "{" then
					key, i = words(i)
					i = skip(i) + 1
				else
					key = #out + 1
				end
				out[key], i = value(i)
				i = skip(i)
				if string.sub(text, i, i) == "," then
					i = skip(i + 1)
				elseif string.sub(text, i, i) ~= close then
					error("the file is cut short", 0)
				end
			end
			return out, i + 1
		end
		for word, means in { ["true"] = true, ["false"] = false, null = "null" } do
			if string.sub(text, i, i + #word - 1) == word then
				return if means == "null" then nil else means, i + #word
			end
		end
		local number = string.match(text, "^-?[%d%.eE+-]+", i)
		if not number or not tonumber(number) then
			error("the file is cut short", 0)
		end
		return tonumber(number), i + #number
	end
	return value(at or 1)
end

-- One block of one of the game's files, decoded: a key of it, such as
-- `inputs` in game.json, or in a scene an object by its id. Nil when it
-- isn't there. A big game's files are far longer than what a tool needs of
-- them, so none is read whole.
function kit.part(path, part)
	local texts, ask = {}, { path = path, part = part }
	while ask do
		local ok, read = pcall(studio.read_game_file, ask)
		if not ok then
			return nil
		end
		table.insert(texts, read.content or "")
		ask = read.next_offset and { path = path, offset = read.next_offset, limit = read.next_limit }
	end
	local text = table.concat(texts)
	local ok, value = pcall(kit.decode, text, string.match(text, '^%s*"[^"]*"%s*:()'))
	return if ok then value else nil
end

-- Every object that matches `ask`, following the answer's pages.
function kit.objects(ask)
	local out = {}
	for _ = 1, 60 do
		local page = studio.query_objects(ask)
		for _, object in page.objects do
			table.insert(out, object)
		end
		if not page.next then
			break
		end
		ask.cursor = page.next
	end
	return out
end

-- One object by its id, with `fields`, or nil.
function kit.object(id, fields)
	local ask = { name = id, fields = fields, limit = 200 }
	for _, object in kit.objects(ask) do
		if object.id == id then
			return object
		end
	end
	return nil
end

-- The objects carrying a behaviour of kind `kind`, as
-- `{ id, name, behaviour, settings, scene }`: `behaviour` is the id it is
-- attached by, and `settings` only what it sets for itself. Reads each
-- one's own lines of its scene, so a big game costs what it finds.
function kit.carriers(kind, most)
	local out = {}
	-- A field asked for makes each line give its file and line too.
	local ask = { ask = "objects", behaviour = kind, group = false, limit = 200, fields = { "position" } }
	for _ = 1, 20 do
		local answer = studio.query_game(ask)
		for _, line in answer.objects or answer.groups or {} do
			if most and #out >= most then
				return out
			end
			local id = string.match(line, "^(%S+)")
			local name = string.match(line, '^%S+ %("(.-)"%)') or id
			local path = string.match(line, "(scenes/%S+%.json):%d+")
			if path then
				local node = kit.part(path, id)
				local behaviour, settings
				for key, one in node and node.behaviours or {} do
					if type(one) == "table" and one.type == kind then
						behaviour, settings = key, one.settings or {}
					end
				end
				if behaviour then
					table.insert(out, {
						id = id,
						name = name,
						behaviour = behaviour,
						settings = settings,
						scene = string.match(path, "scenes/([%w_%-]+)%.json"),
						node = node,
					})
				end
			end
		end
		if not answer.next then
			break
		end
		ask.cursor = answer.next
	end
	return out
end

-- What the runner is on, by the object's id, or nil.
function kit.on(id, kind)
	for _, one in kit.carriers(kind) do
		if one.id == id then
			return one
		end
	end
	return nil
end

-- The character a tool works on: the one asked for or handed, else the one
-- the popup shows, else the one whose parkour is there already, else the
-- first player's own. Answers its object, and its Character movement when
-- it has one.
function kit.character(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local id = kit.given(args.object) or kit.given(handed.object)
	local shown = not id and kit.given(args.who)
	if shown and kit.exists(shown) then
		id = shown
	end
	local walkers = kit.carriers(kit.WALK)
	local function walker(wanted)
		for _, one in walkers do
			if one.id == wanted then
				return one
			end
		end
		return nil
	end
	if not id then
		local runners = kit.carriers(kit.RUNNER, 1)
		id = runners[1] and runners[1].id
	end
	if not id then
		local seat
		for _, one in walkers do
			local player = tonumber(one.node.player) or 0
			if player > 0 and (not seat or player < seat) then
				id, seat = one.id, player
			end
		end
		id = id or (walkers[1] and walkers[1].id)
	end
	if not id then
		return nil, nil
	end
	local object = kit.object(id, kit.BODY)
	return object, walker(id)
end

-- Its numbers ------------------------------------------------------------

-- The runner's `fine` text as settings.
function kit.fine(text)
	local out = {}
	for key, value in string.gmatch(text or "", "([%w_]+)%s*=%s*([%w_%.%-]+)") do
		if value == "true" or value == "on" then
			out[key] = true
		elseif value == "false" or value == "off" then
			out[key] = false
		else
			out[key] = tonumber(value) or value
		end
	end
	return out
end

-- What a character's rules read, from the runner's `settings` as its scene
-- has them: a setting left alone answers with its style's own number.
function kit.reader(settings)
	local fine = kit.fine(settings.fine)
	local style = Moves.styles[settings.style or "arcade"] or {}
	return function(key)
		local own = settings[key]
		if own == "on" then
			return true
		elseif own == "off" then
			return false
		elseif own ~= nil and own ~= "style" then
			return own
		elseif fine[key] ~= nil and not Moves.shown[key] and Moves.takes(key, fine[key]) then
			return fine[key]
		elseif style[key] ~= nil then
			return style[key]
		end
		return Moves.settings[key]
	end
end

-- What a character's body is read from.
kit.BODY = { "player", "collider", "collider_size", "collider_offset", "shape", "body" }

-- What each model was measured as in this run, by its name: many things
-- in a level show the same one.
local measured = {}

-- How big a model was measured before it is scaled, as x, y and z in
-- metres, and how far its lowest point is over its origin, from the game's
-- own list of its files, or nil.
local function measure(model)
	local known = measured[model]
	if known == nil then
		known = false
		local ok, listed = pcall(studio.query_game, { ask = "text", text = `"{model}": \{`, files = { "game.json" } })
		for _, one in ok and listed.lines or {} do
			local at = tonumber(string.match(one, "^game%.json:(%d+)"))
			local good, read = pcall(studio.read_game_file, { path = "game.json", offset = at, limit = 60 })
			local size, rest = string.match(good and read.content or "", '"triangles".-"size"%s*:%s*%[([^%]]*)%]([^{}]*)')
			local wide, tall, deep = string.match(size or "", "([%d%.e+-]+)%s*,%s*([%d%.e+-]+)%s*,%s*([%d%.e+-]+)")
			wide, tall, deep = tonumber(wide), tonumber(tall), tonumber(deep)
			if wide and tall and deep then
				known = { size = { wide, tall, deep }, lowest = tonumber(string.match(rest, '"lowest"%s*:%s*(-?[%d%.]+)')) or 0 }
				break
			end
		end
		measured[model] = known
	end
	if known then
		return known.size, known.lowest
	end
	return nil
end

-- The same for the model an object shows.
function kit.model_size(id)
	local ok, found = pcall(studio.query_game, { ask = "objects", name = id, group = false, limit = 20, fields = { "model" } })
	for _, line in ok and found.objects or {} do
		local model = string.match(line, "^(%S+)") == id and string.match(line, "; model ([%w_%-]+)")
		if model then
			return measure(model)
		end
	end
	return nil
end

-- Three numbers written `(1, 2, 3)` after a field's name on a line of the
-- game's own list, or the usual ones when it sets none.
local function three(line, key, usual)
	local x, y, z = string.match(line, `; {key} %(([%d%.e+-]+), ([%d%.e+-]+), ([%d%.e+-]+)%)`)
	x, y, z = tonumber(x), tonumber(y), tonumber(z)
	return if x and y and z then { x, y, z } else usual
end

-- What stands within `reach` of an object and only shows, nearest first: a
-- model with no collision shape of its own, which a ray goes through. Each
-- is the box it fills, as its lowest and highest points and the corners it
-- stands on. One the object is itself inside is left out, as a whole
-- island in one model is.
function kit.only_shown(object, reach)
	local out = {}
	local ask = {
		ask = "objects", near = { object = object.id, radius = reach }, settings = { "model" }, group = false, limit = 200,
		fields = { "model", "collider", "position", "rotation", "scale" },
	}
	for _ = 1, 8 do
		local ok, page = pcall(studio.query_game, ask)
		for _, line in ok and page.objects or {} do
			local id, model = string.match(line, "^(%S+)"), string.match(line, "; model ([%w_%-]+)")
			local collider = string.match(line, '; collider "?([%w_]+)')
			local size, lowest
			if model and id ~= object.id and (collider == "unset" or collider == "none" or collider == "shape") then
				size, lowest = measure(model)
			end
			if size then
				local at, turned, scale = three(line, "position", { 0, 0, 0 }), three(line, "rotation", { 0, 0, 0 }), three(line, "scale", { 1, 1, 1 })
				if not string.find(line, " in scene ", 1, true) then
					-- One that something else holds: where that puts it.
					local held = kit.object(id)
					at, turned, scale = held and held.position or at, held and held.rotation or turned, held and held.scale or scale
				end
				local turn, wide, deep = math.rad(turned[2]), size[1] * scale[1] / 2, size[3] * scale[3] / 2
				local c, s = math.cos(turn), math.sin(turn)
				local low = at[2] + lowest * scale[2]
				local x, z = object.position[1] - at[1], object.position[3] - at[3]
				if math.abs(x * c - z * s) > wide or math.abs(x * s + z * c) > deep then
					local corners = {}
					for _, corner in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
						local a, b = corner[1] * wide, corner[2] * deep
						table.insert(corners, { at[1] + a * c + b * s, at[3] - a * s + b * c })
					end
					table.insert(out, { id = id, low = low, high = low + size[2] * scale[2], corners = corners })
				end
			end
		end
		if not ok or not page.next then
			break
		end
		ask.cursor = page.next
	end
	return out
end

-- Whether an object that shows a model stops anything: a model does only by
-- a collision shape of its own. `object` has its `collider` field read.
function kit.solid_model(object)
	local shape = object.fields and object.fields.collider and object.fields.collider.text or "shape"
	return shape ~= "none" and shape ~= "shape"
end

-- How tall a character is and how far its soles are under the place it is
-- at, both from its body as the scene sizes it. One that shows a model and
-- says nothing of its body stands on the model's own feet, and is as tall.
function kit.size(object)
	local fields = object.fields or {}
	local up = object.scale[2]
	local own = fields.collider_size and fields.collider_size.vector3
	local shape = fields.collider and fields.collider.text or "shape"
	if shape == "shape" and object.kind ~= "model" and object.kind ~= "object" then
		shape = object.kind
	end
	local tall
	if own then
		tall = own[2]
	elseif object.kind == "model" then
		local size = kit.model_size(object.id)
		tall = size and size[2] or 1.8
	elseif shape == "capsule" then
		tall = 2
	else
		tall = if shape == "shape" then 1.8 else 1
	end
	tall = math.max(0.01, tall * up)
	local moved = fields.collider_offset and fields.collider_offset.vector3
	if moved then
		return tall, tall / 2 - moved[2] * up
	elseif object.kind == "model" and (not own or shape == "shape") then
		return tall, 0
	end
	return tall, tall / 2
end

-- How hard a scene pulls down, as its own file says near its top.
function kit.gravity(scene)
	local ok, read = pcall(studio.read_game_file, { path = `scenes/{scene}.json`, limit = 120 })
	local list = ok and string.match(read.content or "", '"gravity"[^%[%]]*%[([^%]]*)%]')
	local pull = list and string.match(list, "^%s*[^,]+,%s*(-?[%d%.]+)")
	return math.max(0.1, math.abs(tonumber(pull) or 9.81))
end

-- The work a character's dearest step may ask of one script call, in the
-- engine's own units: what a call has online at 120 steps a second, which
-- the plugin is tested to fit.
local STEP_WORK = 577500

-- What the scene's World gives one script call when that is too little for
-- parkour online, as `{ world, share }`: a World whose `call_share` should be
-- `share` percent of a step's script work. Nil when a call has enough. A
-- faster world has less time in each step, and so less work.
function kit.short_of_work(scene)
	for _, one in kit.objects({ settings = { "world" }, fields = { "tick_rate", "script_share", "call_share" }, limit = 200 }) do
		if scene == nil or kit.scene_of(one) == scene then
			local own = one.fields or {}
			local function whole(key, unset, low, high)
				local set = own[key]
				return math.clamp(math.floor(tonumber(set and (set.int or set.number)) or unset), low, high)
			end
			local each = 1000000 // whole("tick_rate", 60, 10, 240) * whole("script_share", 25, 5, 50) // 100
			-- An online player's computer may run eight steps again in one.
			local work = math.max(1000000, each // 9 * 10000)
			local share = math.min(100, math.ceil(STEP_WORK * 100 / work))
			if share > whole("call_share", 25, 25, 100) then
				return { world = one.id, share = share }
			end
		end
	end
	return nil
end

-- What to say of a scene whose World pulls everything towards a point, as on
-- a round planet, or nil. Up is another way at every place there, and the
-- moves are for level ground.
function kit.round(scene)
	for _, one in kit.objects({ settings = { "world" }, fields = { "gravity_towards" }, limit = 200 }) do
		if (scene == nil or kit.scene_of(one) == scene) and (one.fields or {}).gravity_towards then
			return "This world is a round planet, where everything falls towards one point. The moves are for level ground, so characters just walk, run and jump here."
		end
	end
	return nil
end

-- What the rules need to know of a character itself: `walker` is its
-- Character movement.
function kit.me(object, walker, scene)
	local walk = walker and walker.settings or {}
	return {
		tall = kit.size(object),
		run = tonumber(walk.run_speed) or 7,
		jump = tonumber(walk.jump_height) or 1.2,
		gravity = kit.gravity(scene or kit.scene_of(object) or ""),
	}
end

-- The rules' numbers for a character with the Parkour settings `settings`.
function kit.tuned(object, walker, settings, me)
	return Moves.tuned(kit.reader(settings), me or kit.me(object, walker))
end

-- Its edits --------------------------------------------------------------

-- A game value of the right kind for a setting: a choice, a switch, a
-- number, or an object.
function kit.value(v)
	if type(v) == "boolean" then
		return { bool = v }
	elseif type(v) == "number" then
		return { number = v }
	end
	return { text = tostring(v) }
end

function kit.set(object, key, value)
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

-- Adds the edits that give `object` a behaviour of `kind` with `settings`,
-- attaching it as `id` unless it has one already.
function kit.behave(edits, object, kind, id, settings, already)
	if not already then
		table.insert(edits, { edit = "attach_behaviour", object = object, behaviour = id, kind = kind })
	end
	if next(settings) ~= nil then
		table.insert(edits, {
			edit = "configure_behaviour",
			object = object,
			behaviour = if already then already.behaviour else id,
			settings = settings,
		})
	end
end

-- The rules' numbers for a character when just the moves in `only` are on,
-- so what is shown of one move never turns into another.
function kit.alone(read, me)
	return function(only)
		return Moves.tuned(function(key)
			if key == "flow" or kit.MOVE_NAMES[key] then
				return only[key] == true
			end
			return read(key)
		end, me)
	end
end

-- Adds the edits that make a copy of the character `walker` moves for nobody
-- to play: how it looks, walks and is animated, and nothing else it does, so
-- no script of the game's own gets in its way. Answers the copy's id.
function kit.stand_in(edits, walker, name, keeps)
	local n = 2
	while kit.exists(`{walker.id}-{n}`) do
		n += 1
	end
	local id = `{walker.id}-{n}`
	table.insert(edits, { edit = "duplicate_objects", objects = { walker.id } })
	table.insert(edits, { edit = "rename_object", object = id, name = name })
	table.insert(edits, kit.set(id, "player", { int = 0 }))
	local behaviours = {}
	for behaviour, one in walker.node.behaviours or {} do
		local kind = type(one) == "table" and one.type or ""
		if not (kind == kit.WALK or keeps[kind] or string.find(kind, "anim")) then
			table.insert(behaviours, behaviour)
		end
	end
	table.sort(behaviours)
	for _, behaviour in behaviours do
		table.insert(edits, { edit = "detach_behaviour", object = id, behaviour = behaviour })
	end
	return id
end

-- The scene an object from `kit.objects` is in, up through what holds it.
function kit.scene_of(object)
	for _ = 1, 32 do
		local parent = object and object.parent
		if not parent then
			break
		elseif parent.kind == "scene" then
			return parent.id
		end
		object = kit.object(parent.id)
	end
	return nil
end

-- Whether the game holds an object with this id.
function kit.exists(id)
	return kit.object(id) ~= nil
end

-- A new id from `word` that no object has: `word`, `word-2`, `word-3`. A line
-- somebody deleted can have left its posts, which still have its id in theirs.
function kit.new_id(word)
	local taken = {}
	for _, object in kit.objects({ name = word, limit = 200 }) do
		taken[object.id] = true
		local line = string.match(object.id, "^(.+)%-post%-%d+$") or string.match(object.id, "^(.+)%-arm%-%d+$")
		if line then
			taken[line] = true
		end
	end
	if not taken[word] then
		return word
	end
	local n = 2
	while taken[`{word}-{n}`] do
		n += 1
	end
	return `{word}-{n}`
end

-- Whether the game is flat.
function kit.flat()
	local top = studio.read_game_file({ path = "game.json", limit = 8 }).content or ""
	return string.match(top, '\n%s*"space"%s*:%s*"(%w+)"') ~= "3d"
end

-- The game's first scene.
function kit.first_scene()
	return (kit.part("game.json", "scenes") or {})[1]
end

-- The game's controls, by the action.
function kit.inputs()
	return kit.part("game.json", "inputs") or {}
end

-- "F" from "key:f", "the gamepad's right trigger" from "pad:right_trigger".
function kit.spoken(binding)
	local kind, key = string.match(binding, "^(%w+):(.+)$")
	key = string.gsub(key or binding, "_", " ")
	if kind == "key" then
		return if #key == 1 then string.upper(key) else string.gsub(key, "^%l", string.upper)
	end
	return `the {if kind == "pad" then "gamepad's" else kind} {key}`
end

-- The key a player does each move with, by the move, from the game's own
-- controls: what the settings `fine` and the character's movement name them.
function kit.keys(settings, walker, inputs)
	local fine, walk = kit.fine(settings.fine), walker and walker.settings or {}
	local jump, crouch = kit.given(walk.jump) or "jump", kit.given(walk.crouch) or "crouch"
	local out = {}
	for move, action in {
		slide = kit.given(fine.slide_key) or crouch,
		vault = jump, wall_run = jump, zipline = jump, rail = jump,
		grapple = kit.given(fine.grapple_key) or "grapple",
		roll = kit.given(fine.slide_key) or crouch,
		dash = kit.given(fine.dash_key) or "dash",
	} do
		local first = inputs[action] and (inputs[action].bindings or {})[1]
		out[move] = if first then (string.gsub(kit.spoken(first), "^the ", "")) else nil
	end
	return out
end

-- The first of `choices` that no control of the game uses, or nil.
function kit.free_key(inputs, choices)
	local used = {}
	for _, action in inputs do
		for _, binding in type(action) == "table" and action.bindings or {} do
			used[tostring(binding)] = true
		end
	end
	for _, choice in choices do
		if not used[choice] then
			return choice
		end
	end
	return nil
end

return kit
