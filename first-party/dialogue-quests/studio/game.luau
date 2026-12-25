-- Reading the open game for the kit's tools: its objects from the scene
-- files, its declared state and controls from game.json, and its
-- dialogue and mission files. Each is read once a run and kept here, so a
-- tool that asks twice pays once. Reads see the game as the run started.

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
			error("The kit couldn't read " .. path .. " in full. Check the file and try again. Nothing changed.", 0)
		end
		local content = answer.content
		if answer.cut and string.sub(content, -1) ~= "\n" then
			error(path .. " has a line too long for the kit to read whole, so it changed nothing.", 0)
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
	error(path .. " is too long for the kit to read whole, so it changed nothing.", 0)
end
game.read_whole = read_whole

--- Every file of the game, as list_game_files gives them.
function game.files()
	if not cache.files then
		local listing = studio.list_game_files(studio.object())
		if type(listing) ~= "table" or type(listing.files) ~= "table" or listing.cut then
			error("The kit couldn't read the complete game file list. Nothing changed.", 0)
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
			error("The kit couldn't read game.json. Check the game file before editing.", 0)
		end
		cache.main = value
	end
	return cache.main
end

--- The shared state the game declares, by component, in the form an edit
--- declares it: {label, fields = {[key] = {label, kind = {kind, …},
--- default}}}. game.json writes a field's type beside its label, and its
--- default plain.
function game.state()
	if cache.state then
		return cache.state
	end
	local out = {}
	local state = game.main().state
	for id, component in if type(state) == "table" then state else {} do
		local fields = {}
		if type(component) == "table" and type(component.fields) == "table" then
			for key, field in component.fields do
				local kind = {}
				for name, value in field do
					if name ~= "label" and name ~= "default" and name ~= "type" then
						kind[name] = value
					end
				end
				kind.kind = field.type
				fields[key] = {
					label = field.label,
					kind = kind,
					-- A choice's value is words.
					default = { [if field.type == "choice" then "text" else field.type] = field.default },
				}
			end
		end
		out[id] = { label = if type(component) == "table" then component.label else nil, fields = fields }
	end
	cache.state = out
	return out
end

--- Whether the game declares the shared-state component `key`.
function game.declares(key: string): boolean
	return game.state()[key] ~= nil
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

local function walk(node, scene: string, out)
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
			for key, fields in node.state do
				state[key] = if type(fields) == "table" then fields else {}
			end
		end
		local player = node.player
		table.insert(out, {
			id = node.id,
			name = if type(node.name) == "string" then node.name else node.id,
			scene = scene,
			player = type(player) == "number" and player >= 1,
			template = node.template == true or node.player_template == true,
			joins = node.player_template == true,
			behaviours = behaviours,
			state = state,
			item = node.item ~= nil,
		})
	end
	if type(node.children) == "table" then
		for _, child in node.children do
			walk(child, scene, out)
		end
	end
end

--- Every object of every scene: {id, name, scene, player, behaviours =
--- {[id] = {kind, settings}}, state = {[component] = its fields}}.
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
				error("The kit couldn't read " .. path .. ". Check the scene before editing.", 0)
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

--- The game's player objects, and the player template each player who
--- joins is given a copy of.
function game.players()
	local out = {}
	for _, object in game.objects() do
		if object.player or object.joins then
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

--- The game's dialogue files: {id, path, text}, by id.
function game.dialogues()
	if cache.dialogues then
		return cache.dialogues
	end
	local out = {}
	for _, path in game.paths("dialogue/") do
		local id = string.match(path, "^dialogue/(.-)%.yarn$")
		if id then
			table.insert(out, { id = id, path = path, text = read_whole(path) })
		end
	end
	cache.dialogues = out
	return out
end

--- The game's missions: {id, mission}, by id; a file that isn't JSON
--- has mission nil.
function game.missions()
	if cache.missions then
		return cache.missions
	end
	local out = {}
	for _, path in game.paths("missions/") do
		local id = string.match(path, "^missions/(.-)%.json$")
		if id then
			local ok, mission = pcall(function()
				return json.decode(read_whole(path))
			end)
			table.insert(out, { id = id, mission = if ok and mission ~= json.null then mission else nil })
		end
	end
	cache.missions = out
	return out
end

--- The text of the game's file at `path`, or nil when it has none.
function game.text(path: string): string?
	for _, found in game.paths(path) do
		if found == path then
			return read_whole(path)
		end
	end
	return nil
end

--- The game's screens/hud.html, or nil when it has none.
function game.hud(): string?
	return game.text("screens/hud.html")
end

return game
