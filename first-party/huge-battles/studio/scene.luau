-- What else a battle needs of the open game: its controls, who plays it,
-- its cameras and its HUD. Each is read once a run, as the run started.
local Json = require("./json")

local Scene = {}

local whole = {}

-- A whole file of the game, however long.
local function read_whole(path: string): string
	if whole[path] then
		return whole[path]
	end
	local parts, offset = {}, nil
	for _ = 1, 64 do
		local answer = studio.read_game_file({ path = path, offset = offset })
		local content = answer.content or ""
		if answer.cut and string.sub(content, -1) ~= "\n" then
			break
		end
		table.insert(parts, content)
		if not answer.cut then
			whole[path] = table.concat(parts)
			return whole[path]
		elseif not answer.next_offset then
			break
		end
		offset = answer.next_offset
	end
	error(`{path} is too long to read whole, so nothing changed.`, 0)
end
Scene.read_whole = read_whole

local inputs = nil

-- Whether the game declares the control `id`.
function Scene.has_control(id: string): boolean
	if not inputs then
		local text = read_whole("game.json")
		local main = Json.read(text, string.find(text, "{", 1, true) or 1)
		inputs = if type(main) == "table" and type(main.inputs) == "table" then main.inputs else {}
	end
	return inputs[id] ~= nil
end

-- The game's HUD, or nil when it has none.
function Scene.hud(): string?
	if whole.hud == nil then
		whole.hud = false
		for _, file in studio.list_game_files({}).files or {} do
			if file.path == "screens/hud.html" then
				whole.hud = read_whole(file.path)
			end
		end
	end
	return whole.hud or nil
end

-- The game's scenes in its own order, each `{id, name}`, and the one it
-- starts in.
local scenes, begins = nil, nil
-- What each scene's file says of itself, as far as it was read.
local heads = {}

function Scene.all(): { any }
	if scenes then
		return scenes
	end
	local names, first = {}, {}
	for i, one in studio.read_game({}).scenes or {} do
		names[one.id], first[i] = one.name or one.id, one.id
	end
	-- Their order stands near the top of the game's main file. A game of a
	-- few scenes is answered whole without it.
	local head = studio.read_game_file({ path = "game.json", limit = 200 })
	local text = head.content or ""
	local function said(pattern: string)
		local _, at = string.find(text, pattern)
		if not at and (head.cut or head.next_offset) then
			text, head = read_whole("game.json"), {} :: any
			_, at = string.find(text, pattern)
		end
		return if at then Json.read(text, at + 1) else nil
	end
	local order = said('\n  "scenes"%s*:')
	begins = said('\n  "start_scene"%s*:')
	scenes = {}
	for i, id in if type(order) == "table" and #order >= #first then order else first do
		scenes[i] = { id = id, name = names[id] }
	end
	return scenes
end

-- A scene this run adds, at a place in the game's order.
function Scene.add(id: string, name: string, at: number)
	table.insert(Scene.all(), math.min(at, #Scene.all() + 1), { id = id, name = name, new = true })
	heads[id] = { name = name }
end

-- Whether this run adds the scene, so the game as it is read hasn't it yet.
function Scene.is_new(id: string): boolean
	for _, one in Scene.all() do
		if one.id == id then
			return one.new == true
		end
	end
	return false
end

-- One it moves to another place, and one it takes out.
function Scene.move(id: string, at: number?)
	local list = Scene.all()
	for i, one in list do
		if one.id == id then
			table.remove(list, i)
			if at then
				table.insert(list, math.max(1, math.min(at, #list + 1)), one)
			end
			break
		end
	end
	if begins == id and not at then
		begins = nil
	end
end

-- The scene the game starts in: the one it says, or its first. Nil when it
-- has none yet.
function Scene.start(): string?
	local list = Scene.all()
	return begins or (list[1] and list[1].id)
end

function Scene.start_in(id: string, edits)
	Scene.all()
	begins = id
	table.insert(edits, { edit = "set_start_scene", scene = id })
end

-- Says what a scene is, and keeps what it says of itself besides.
function Scene.describe(id: string, kind: string, edits)
	local about = Scene.about(id)
	if about.kind ~= kind then
		about.kind = kind
		table.insert(edits, { edit = "describe_scene", scene = id, kind = kind, description = about.description })
	end
end

-- An id no scene has, from its name.
function Scene.free(name: string): string
	local words = string.gsub(string.gsub(string.lower(name), "[^%w]+", "_"), "^_*(.-)_*$", "%1")
	words = string.sub(if string.match(words, "^%a") then words else `level_{words}`, 1, 40)
	words = string.gsub(words, "_+$", "")
	local had = {}
	for _, one in Scene.all() do
		had[one.id] = true
	end
	local id, n = words, 2
	while had[id] do
		id = `{words}_{n}`
		n += 1
	end
	return id
end

-- What a scene's own file says of it: its name, its kind and its
-- description.
function Scene.about(id: string): any
	if heads[id] then
		return heads[id]
	end
	local out: any = {}
	-- Written before its objects, which may be long.
	local text = studio.read_game_file({ path = `scenes/{id}.json`, limit = 12 }).content or ""
	local stop = string.find(text, '"children"%s*:') or #text + 1
	for _, key in { "name", "kind", "description" } do
		local _, at = string.find(text, `"{key}"%s*:`)
		if at and at < stop then
			out[key] = Json.read(text, at + 1)
		end
	end
	heads[id] = out
	return out
end

-- Calls a scene something else, for the rest of this run.
function Scene.rename(id: string, name: string)
	for _, one in Scene.all() do
		one.name = if one.id == id then name else one.name
	end
	if heads[id] then
		heads[id].name = name
	end
end

-- What a scene is called.
function Scene.name(id: string): string
	for _, one in Scene.all() do
		if one.id == id then
			one.name = one.name or Scene.about(id).name
			return one.name or id
		end
	end
	return id
end

-- The ids of the objects with a setting, such as "camera = true", in the
-- scene `under` or in the whole game.
local function where(condition: string, under: string?): { string }
	local out = {}
	local answer = studio.query_game({ ask = "objects", settings = { condition }, under = under, group = false, limit = 200 })
	for _, line in answer.objects or answer.groups or {} do
		local id = string.match(line, "^(%S+)")
		if id then
			table.insert(out, id)
		end
	end
	return out
end

-- The objects of a scene that players control, the ones that are cameras,
-- and its world with whether that says how far shadows reach.
function Scene.players(scene: string?): { string }
	return where("player > 0", scene)
end

function Scene.cameras(scene: string?): { string }
	return where("camera = true", scene)
end

function Scene.worlds(scene: string?): { string }
	return where("world = true", scene)
end

function Scene.shadows(scene: string?): { string }
	return where("sun_shadow_distance", scene)
end

-- A view from above stands further off than a world's shadows reach unless
-- it says so, and armies with no shadows seem to float. Has those of the
-- object `world` reach `metres`.
function Scene.shadows_reach(world: string, edits, metres: number)
	for key, value in { sun_shadow_distance = metres, sun_shadow_split_lambda = 0.3 } do
		table.insert(edits, { edit = "set_setting", target = { on = "object", object = world, key = key }, value = { number = value } })
	end
end

-- Whether the game is online with every player's computer working out the
-- whole of it, instead of the host doing that for everybody.
function Scene.everybody_runs_it(): boolean
	if #where("online_runs = everything") > 0 then
		return #where("online_preset") > #where("online_preset = \"off\"")
	end
	return #where("online_runs") == 0 and #where("online_preset = action") + #where("online_preset = duel") > 0
end

-- The controls a battle is played with: what each is called and what it is
-- first bound to. A player changes them as any game's.
local CONTROLS = {
	{ "battle", "Battle orders", {} },
	{ "battle_add", "Pick more", { "key:shift_left" } },
	{ "battle_all", "Pick every regiment", { "key:g", "pad:up" } },
	{ "battle_hold", "Hold", { "key:h", "pad:west" } },
	{ "battle_charge", "Charge", { "key:c", "pad:north" } },
	{ "battle_withdraw", "Withdraw", { "key:x", "pad:east" } },
	{ "battle_form", "Next formation", { "key:f", "pad:right" } },
	{ "battle_begin", "Begin battle", { "key:enter", "pad:start" } },
	{ "battle_pause", "Stop the clock", { "key:p", "pad:select" } },
}

-- The ones that look over the field from above.
local LOOKS = {
	{ "battle_turn", "Turn the view", { "mouse:middle", "key:alt_left" } },
	{ "zoom_in", "Zoom in", { "key:e", "pad:right_trigger" } },
	{ "zoom_out", "Zoom out", { "key:q", "pad:left_trigger" } },
}
local DEEP = {
	{ "forward", "Look ahead", { "key:w", "key:arrow_up" } },
	{ "back", "Look back", { "key:s", "key:arrow_down" } },
	{ "left", "Look left", { "key:a", "key:arrow_left" } },
	{ "right", "Look right", { "key:d", "key:arrow_right" } },
}
local FLAT = {
	{ "up", "Look up", { "key:w", "key:arrow_up" } },
	{ "down", "Look down", { "key:s", "key:arrow_down" } },
	{ "left", "Look left", { "key:a", "key:arrow_left" } },
	{ "right", "Look right", { "key:d", "key:arrow_right" } },
}

-- Declares the controls the game doesn't have yet. `above` adds the ones
-- that look over the field.
function Scene.controls(edits, three_d: boolean, above: boolean)
	local lists = { CONTROLS }
	if above then
		table.insert(lists, if three_d then DEEP else FLAT)
		if three_d then
			table.insert(lists, LOOKS)
		end
	end
	for _, list in lists do
		for _, control in list do
			if not Scene.has_control(control[1]) then
				inputs[control[1]] = true
				table.insert(edits, {
					edit = "set_input", action = control[1], definition = { label = control[2], bindings = control[3] },
				})
			end
		end
	end
end

return Scene
