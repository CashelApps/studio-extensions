-- Reading the open game for the workshop's tools: its objects from the
-- scene files, its declared state and controls from game.json, its modules
-- and its HUD. Each is read once a run and kept here, so a tool that asks
-- twice pays once. Reads see the game as the run started, and `changes` holds
-- what the run has changed since.

local json = require("./json")

local game = {}

local cache = {}

--- The edits this run has made, in order, for what has to know the game as it
--- is now rather than as the run found it.
game.changes = {}

--- Remembers `edits` as made.
function game.change(edits)
	for _, edit in edits do
		table.insert(game.changes, edit)
	end
end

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
			error("The workshop couldn't read " .. path .. " in full. Check the file and try again.", 0)
		end
		local content = answer.content
		if answer.cut and string.sub(content, -1) ~= "\n" then
			error(path .. " has a line too long for the workshop to read whole, so it changed nothing.", 0)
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
	error(path .. " is too long for the workshop to read whole, so it changed nothing.", 0)
end
game.read_whole = read_whole

--- Every file of the game, as list_game_files gives them.
function game.files()
	if not cache.files then
		local listing = studio.list_game_files(studio.object())
		if type(listing) ~= "table" or type(listing.files) ~= "table" or listing.cut then
			error("The workshop couldn't read the complete game file list.", 0)
		end
		for _, file in listing.files do
			if type(file) ~= "table" or type(file.path) ~= "string" then
				error("The game file list contains an unreadable path.", 0)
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
			error("The workshop couldn't read game.json. Check the game file before editing.", 0)
		end
		cache.main = value
	end
	return cache.main
end

--- Whether the game declares the shared-state component `key`.
function game.declares(key: string): boolean
	return game.declared(key) ~= nil
end

--- What the game declares for the shared-state component `key`, as
--- `{ label, fields }`, or nil.
function game.declared(key: string)
	local state = game.main().state
	local has = type(state) == "table" and state[key]
	if type(has) ~= "table" then
		return nil
	end
	return { label = has.label or key, fields = if type(has.fields) == "table" then has.fields else {} }
end

--- Whether the game has the control `id`.
function game.has_control(id: string): boolean
	local inputs = game.main().inputs
	if type(inputs) ~= "table" then
		return false
	end
	if inputs[id] ~= nil then
		return true
	end
	for _, input in inputs do
		if type(input) == "table" and input.id == id then
			return true
		end
	end
	return false
end

--- The ids of the game's materials, in order.
function game.materials(): { string }
	local materials = game.main().materials
	local out = {}
	if type(materials) == "table" then
		for key, material in materials do
			local id = if type(key) == "string" then key else type(material) == "table" and material.id
			if type(id) == "string" then
				table.insert(out, id)
			end
		end
		table.sort(out)
	end
	return out
end

--- Whether the game has the material `id`.
function game.has_material(id: string): boolean
	return table.find(game.materials(), id) ~= nil
end

local function walk(node, scene: string, out, parent: string?)
	if type(node) ~= "table" then
		return
	end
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
		table.insert(out, {
			id = node.id,
			name = if type(node.name) == "string" then node.name else node.id,
			scene = scene,
			parent = parent,
			player = type(player) == "number" and player >= 1,
			template = node.template == true or node.player_template == true,
			behaviours = behaviours,
			state = state,
			settings = node,
			bind = if type(node.bind) == "table" then node.bind else {},
		})
	end
	if type(node.children) == "table" then
		for _, child in node.children do
			walk(child, scene, out, if type(node.id) == "string" then node.id else parent)
		end
	end
end

--- Every object of every scene: {id, name, scene, parent, player,
--- template, settings (its own, by name), bind = {[slot] = asset},
--- behaviours = {[id] = {kind, settings}}, state = {[component] = true}}.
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
				error("The workshop couldn't read " .. path .. ". Check the scene before editing.", 0)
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

--- How many objects of the game have a behaviour of kind `kind`. The Studio
--- counts them itself, so it is quick in a game of any size.
function game.count_of(kind: string): number
	return studio.query_game({ ask = "objects", behaviour = kind, limit = 1 }).matched or 0
end

--- How many objects of the game set what `setting` says, such as `player>0`.
function game.count_with(setting: string): number
	return studio.query_objects({ settings = { setting }, limit = 1 }).matched or 0
end

--- Whether any scene has `words` in it, as the file writes them.
function game.scenes_say(words: string): boolean
	local answer = studio.query_game({ ask = "text", text = words, files = { "scenes/" }, limit = 1 })
	return (answer.matches or 0) > 0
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

--- What the game's file at `path` says, or nil when it has none.
function game.text(path: string): string?
	for _, found in game.paths(path) do
		if found == path then
			return read_whole(path)
		end
	end
	return nil
end

--- The source of the game's module `id`, or nil when it has none.
function game.module(id: string): string?
	return game.text(`modules/{id}.luau`)
end

--- The game's screens/hud.html, or nil when it has none.
function game.hud(): string?
	return game.text("screens/hud.html")
end

return game
