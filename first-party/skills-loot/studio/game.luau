-- Reading the open game for the plugin's tools: its objects from the scene
-- files, and its declared state, controls, looks and modules from its main
-- file. Each is read once a run and kept here, so a tool that asks twice
-- pays once. Reads see the game as the run started.

local json = require("./json")

local game = {}

local cache = {}

-- The whole of the file at `path`. Each page ends with its last line's
-- line ending, so the pages join as they are. A line too long for a page
-- or a file too long for 64 of them stops the run, as writing back what
-- was read would cut the file.
local function read_whole(path: string): string
	local parts = {}
	local offset = nil
	for _ = 1, 64 do
		local answer = studio.read_game_file({ path = path, offset = offset })
		if type(answer) ~= "table" or type(answer.content) ~= "string" then
			error("Skills and Loot couldn't read " .. path .. " in full. Check the file and try again. Nothing changed.", 0)
		end
		local content = answer.content
		if answer.cut and string.sub(content, -1) ~= "\n" then
			error(path .. " has a line too long for Skills and Loot to read whole, so it changed nothing.", 0)
		end
		table.insert(parts, content)
		if not answer.cut then
			return table.concat(parts)
		end
		if not answer.next_offset then
			break
		end
		offset = answer.next_offset
	end
	error(path .. " is too long for Skills and Loot to read whole, so it changed nothing.", 0)
end
game.read_whole = read_whole

--- Every file of the game, as list_game_files gives them.
function game.files()
	if not cache.files then
		local listing = studio.list_game_files(studio.object())
		if type(listing) ~= "table" or type(listing.files) ~= "table" or listing.cut then
			error("Skills and Loot couldn't read the complete game file list. Nothing changed.", 0)
		end
		for _, file in listing.files do
			if type(file) ~= "table" or type(file.path) ~= "string" then
				error("The game file list contains an unreadable path. Nothing changed.", 0)
			end
		end
		cache.files = listing.files
	end
	return cache.files
end

--- The paths of the game's files that start with `prefix`, in order.
function game.paths(prefix: string): { string }
	local out = {}
	for _, file in game.files() do
		if string.sub(file.path, 1, #prefix) == prefix then
			table.insert(out, file.path)
		end
	end
	table.sort(out)
	return out
end

--- game.json, read as JSON.
function game.main()
	if not cache.main then
		local ok, value = pcall(function()
			return json.decode(read_whole("game.json"))
		end)
		if not ok or type(value) ~= "table" or value == json.null then
			error("Skills and Loot couldn't read game.json. Check the game file before editing.", 0)
		end
		cache.main = value
	end
	return cache.main
end

--- Whether the game declares the shared-state component `key`.
function game.declares(key: string): boolean
	local state = game.main().state
	return type(state) == "table" and state[key] ~= nil
end

local function walk(node, scene: string, out, parent)
	if type(node) ~= "table" then
		return
	end
	local object = parent
	if type(node.id) == "string" then
		local behaviours = {}
		if type(node.behaviours) == "table" then
			for id, b in node.behaviours do
				if type(b) == "table" then
					behaviours[id] = {
						kind = b.type,
						settings = if type(b.settings) == "table" then b.settings else {},
					}
				end
			end
		end
		local state = {}
		if type(node.state) == "table" then
			for key in node.state do
				state[key] = true
			end
		end
		local player = node.player
		object = {
			id = node.id,
			name = if type(node.name) == "string" then node.name else node.id,
			scene = scene,
			player = type(player) == "number" and player >= 1,
			template = node.template == true or node.player_template == true,
			behaviours = behaviours,
			state = state,
			node = node,
			parent = parent,
		}
		table.insert(out, object)
	end
	if type(node.children) == "table" then
		for _, child in node.children do
			walk(child, scene, out, object)
		end
	end
end

--- Every object of every scene: {id, name, scene, player, behaviours =
--- {[id] = {kind, settings}}, state = {[component] = true}, parent = the
--- object it is inside}.
function game.objects()
	if cache.objects then
		return cache.objects
	end
	local out = {}
	for _, path in game.paths("scenes/") do
		if string.sub(path, -5) == ".json" then
			local ok, scene = pcall(function()
				return json.decode(read_whole(path))
			end)
			if not ok or type(scene) ~= "table" or scene == json.null then
				error("Skills and Loot couldn't read " .. path .. ". Check the scene before editing.", 0)
			end
			local name = string.match(path, "^scenes/(.-)%.json$") or path
			walk(scene, name, out)
		end
	end
	cache.objects = out
	return out
end

--- The object with id `id`, or nil.
function game.object(id: string)
	for _, object in game.objects() do
		if object.id == id then
			return object
		end
	end
	return nil
end

--- The game's player objects.
function game.players()
	local out = {}
	for _, object in game.objects() do
		if object.player then
			table.insert(out, object)
		end
	end
	return out
end

--- The first behaviour of `object` of kind `kind`: its id and itself.
function game.behaviour_of(object, kind: string)
	local ids = {}
	for id in object.behaviours do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		if object.behaviours[id].kind == kind then
			return id, object.behaviours[id]
		end
	end
	return nil, nil
end

--- Whether the game has anything called `id` in a part of its main file,
--- such as `inputs` or `materials`.
function game.has_in(part: string, id: string): boolean
	local held = game.main()[part]
	if type(held) ~= "table" then
		return false
	end
	if held[id] ~= nil then
		return true
	end
	for _, one in held do
		if type(one) == "table" and one.id == id then
			return true
		end
	end
	return false
end

--- Whether the game is flat (2D) rather than 3D.
function game.flat(): boolean
	return game.main().space ~= "3d"
end

--- Whether the game has a file at `path`.
function game.has_file(path: string): boolean
	for _, file in game.files() do
		if file.path == path then
			return true
		end
	end
	return false
end

--- A module's text, or nil when the game has none of that name.
function game.module(name: string): string?
	local path = `modules/{name}.luau`
	return if game.has_file(path) then read_whole(path) else nil
end

--- A screen's text, or nil when the game has none of that name.
function game.screen(name: string): string?
	local path = `screens/{name}.html`
	return if game.has_file(path) then read_whole(path) else nil
end

--- The scene the game starts in.
function game.first_scene(): string?
	local scenes = game.main().scenes
	if type(scenes) == "table" and type(scenes[1]) == "string" then
		return scenes[1]
	end
	for _, path in game.paths("scenes/") do
		local name = string.match(path, "^scenes/(.-)%.json$")
		if name then
			return name
		end
	end
	return nil
end

--- The scene play starts in: the one the game says, else its first.
function game.start_scene(): string?
	local start = game.main().start_scene
	return if type(start) == "string" then start else game.first_scene()
end

--- The ids of what the game keeps in a part of its main file, such as its
--- `rules`, the scripts no object carries, or its `ai_players`.
function game.ids_in(part: string): { string }
	local out = {}
	local list = game.main()[part]
	for key, one in if type(list) == "table" then list else {} do
		if type(one) == "table" and type(one.id) == "string" then
			table.insert(out, one.id)
		elseif type(key) == "string" then
			table.insert(out, key)
		end
	end
	table.sort(out)
	return out
end

--- Every object by its id.
function game.by_id()
	if not cache.by_id then
		cache.by_id = {}
		for _, object in game.objects() do
			cache.by_id[object.id] = object
		end
	end
	return cache.by_id
end

return game
