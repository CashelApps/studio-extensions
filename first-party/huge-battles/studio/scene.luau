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

-- The ids of the objects with a setting, such as "camera = true".
local function where(condition: string): { string }
	local out = {}
	local answer = studio.query_game({ ask = "objects", settings = { condition }, group = false, limit = 200 })
	for _, line in answer.objects or answer.groups or {} do
		local id = string.match(line, "^(%S+)")
		if id then
			table.insert(out, id)
		end
	end
	return out
end

-- The objects players control, and the ones that are cameras.
function Scene.players(): { string }
	return where("player > 0")
end

function Scene.cameras(): { string }
	return where("camera = true")
end

-- A view from above stands further off than a world's shadows reach unless
-- it says so, and armies with no shadows seem to float. Has the world's
-- reach `metres`, unless the game has already chosen. Answers whether it did.
function Scene.shadows_reach(edits, metres: number): boolean
	local world = where("world = true")[1]
	if not world or #where("sun_shadow_distance") > 0 then
		return false
	end
	for key, value in { sun_shadow_distance = metres, sun_shadow_split_lambda = 0.3 } do
		table.insert(edits, { edit = "set_setting", target = { on = "object", object = world, key = key }, value = { number = value } })
	end
	return true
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
