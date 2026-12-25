-- The open game, as the tools need it: whether it is flat, who plays, which
-- of the plugin's parts it has, its encounter book, and who stands where.
-- Everything is looked up through the game's index, so a big game is asked
-- a few short questions instead of being read whole.
local Rules = require("../game/rules")
local Book = require("./book")
local Json = require("./json")

local Game = {}
Game.PANEL = "fights"
Game.FIGHTER = "cashel.boss_fights.fighter"
Game.MARK = "cashel.boss_fights.mark"
Game.ARENA = "cashel.boss_fights.arena"
Game.BAR = "cashel.boss_fights.boss_bar"
Game.SHADER = "cashel-boss_fights-warning"
Game.BARRIER = "cashel-boss_fights-barrier"
Game.WARNING, Game.SHOT = "boss-mark", "boss-shot"

local kept = {}

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------

-- The index's lines for a question, each read into `{ id, name, path, at,
-- x, y, z, deep, line }`.
local function ask(question)
	question.ask = "objects"
	question.group = false
	question.limit = question.limit or 200
	local answer = studio.query_game(question)
	local out = {}
	for _, line in ipairs(answer.objects or answer.groups or {}) do
		local id = string.match(line, "^(%S+)")
		if id then
			local one = { id = id, line = line, name = string.match(line, '^%S+ %("(.-)"%)') or id }
			one.path, one.at = string.match(line, " (scenes/%S-%.json):(%d+)")
			one.at = tonumber(one.at)
			one.scene = one.path and string.match(one.path, "^scenes/(.-)%.json$")
			local inside = string.match(line, "position %(([^%)]*)%)")
			local n = 0
			for part in string.gmatch(inside or "", "[^,%s]+") do
				n += 1
				one[n == 1 and "x" or n == 2 and "y" or "z"] = tonumber(part) or 0
			end
			one.deep = n >= 3
			out[#out + 1] = one
		end
	end
	return out
end
Game.ask = ask

-- One object of the game by its id, or nil.
function Game.object(id, fields)
	if type(id) ~= "string" or id == "" then
		return nil
	end
	for _, one in ipairs(ask({ name = id .. "*", fields = fields or { "position", "behaviours" } })) do
		if one.id == id then
			return one
		end
	end
	return nil
end

function Game.exists(id)
	return Game.object(id, {}) ~= nil
end

-- The one thing a file of the game writes from a line on, read to its end
-- however long it is, or nil when nothing whole starts there.
function Game.written_at(path, line)
	local text, offset, limit = "", line, 160
	for _ = 1, 64 do
		local answer = studio.read_game_file({ path = path, offset = offset, limit = limit })
		text ..= answer.content or ""
		local open = string.find(text, "{", 1, true)
		local value = open and Json.read(text, open)
		if type(value) == "table" then
			return value
		elseif not answer.next_offset then
			return nil
		end
		offset, limit = answer.next_offset, 2000
	end
	return nil
end

-- An object as its scene writes it: its settings, and its behaviours with
-- theirs. `one` comes from the index.
function Game.node(one)
	local node = one and one.path and one.at and Game.written_at(one.path, math.max(1, one.at - 1))
	return node and node.id == one.id and node or nil
end

-- What the game says of a model: how far above its place its lowest point is
-- (`lowest`, 0 for one that stands on its place) and how tall it is (`tall`),
-- in metres. Both are 0 where the game doesn't say.
function Game.model(model)
	local found = studio.query_game({ ask = "text", text = '"' .. model .. '": {', limit = 20 }).lines
	for _, line in ipairs(found or {}) do
		local path, at = string.match(line, "^(%S-):(%d+) ")
		local asset = path and Game.written_at(path, tonumber(at))
		if asset and asset.kind == "model" then
			local facts = type(asset.model) == "table" and asset.model or {}
			local size = type(facts.size) == "table" and facts.size or {}
			return { lowest = tonumber(facts.lowest) or 0, tall = tonumber(size[2]) or 0 }
		end
	end
	return { lowest = 0, tall = 0 }
end

function Game.lowest(model)
	return Game.model(model).lowest
end

-- The first behaviour of a kind on a node: the id it goes by there, and its
-- settings.
function Game.carries(node, kind)
	local ids = {}
	for id, behaviour in pairs(type(node) == "table" and type(node.behaviours) == "table" and node.behaviours or {}) do
		if type(behaviour) == "table" and behaviour.type == kind then
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	if not ids[1] then
		return nil
	end
	local settings = node.behaviours[ids[1]].settings
	return ids[1], type(settings) == "table" and settings or {}
end

function Game.files()
	if not kept.files then
		kept.files = {}
		for _, file in ipairs(studio.list_game_files({}).files or {}) do
			kept.files[file.path] = file
		end
	end
	return kept.files
end

-- A whole file of the game, or nil when it has none of that name.
function Game.file(path)
	if not Game.files()[path] then
		return nil
	end
	local parts, offset = {}, nil
	for _ = 1, 64 do
		local answer = studio.read_game_file({ path = path, offset = offset })
		local content = answer.content or ""
		parts[#parts + 1] = content
		if not answer.next_offset then
			if answer.cut then
				break
			end
			return table.concat(parts)
		end
		offset = answer.next_offset
	end
	error(path .. " is too long to read whole, so nothing was changed.", 0)
end

-- The game's HUD, "" when it has none.
function Game.hud()
	return Game.file("screens/hud.html") or ""
end

-- Whether the game has a font. Without one its screens draw no words at all.
function Game.lettered()
	if kept.lettered == nil then
		local counts = studio.query_game({ ask = "overview" }).counts
		local assets = type(counts) == "table" and type(counts.assets) == "table" and counts.assets or {}
		kept.lettered = (tonumber(assets.font) or 0) > 0
	end
	return kept.lettered
end

---------------------------------------------------------------------------
-- The game
---------------------------------------------------------------------------

-- What a player's own behaviours say of how they move and what they have.
local WALKS = { "speed", "walk_speed", "run_speed", "max_speed" }

-- The scene, whether it is flat, seen from above or side-on, and its players.
function Game.look()
	if kept.look then
		return kept.look
	end
	local top = studio.read_game_file({ path = "game.json", limit = 40 }).content or ""
	local three_d = string.match(top, '"space"%s*:%s*"(%w+)"') == "3d"
	local players = ask({ is = { "player" }, fields = { "position", "player", "behaviours" }, limit = 16 })
	table.sort(players, function(a, b)
		local pa = tonumber(string.match(a.line, "player (%d+)")) or 99
		local pb = tonumber(string.match(b.line, "player (%d+)")) or 99
		return pa == pb and a.id < b.id or pa < pb
	end)
	local scene = players[1] and players[1].scene
	if not scene then
		local read = studio.read_game({})
		scene = read.scenes and read.scenes[1] and read.scenes[1].id
	end
	local world = "ground"
	if not three_d then
		world = "side"
		for _, one in ipairs(ask({ settings = { "gravity" }, fields = { "gravity" }, limit = 4 })) do
			local down = string.match(one.line, "gravity %([^,%)]*,%s*([^,%)]*)%)")
			if down and math.abs(tonumber(down) or 20) < 0.01 then
				world = "top"
			end
		end
	end
	local files = Game.files()
	kept.look = {
		scene = scene,
		three_d = three_d,
		world = world,
		players = players,
		has = {
			fighter = files["behaviours/" .. Game.FIGHTER .. ".json"] ~= nil,
			mark = files["behaviours/" .. Game.MARK .. ".json"] ~= nil,
			arena = files["behaviours/" .. Game.ARENA .. ".json"] ~= nil,
			bar = files["behaviours/" .. Game.BAR .. ".json"] ~= nil,
			shader = files["shaders/" .. Game.SHADER .. ".glsl"] ~= nil,
			barrier = files["shaders/" .. Game.BARRIER .. ".glsl"] ~= nil,
		},
	}
	return kept.look
end

function Game.ready(look)
	local has = look.has
	return has.fighter and has.mark and has.arena and has.bar and ((has.shader and has.barrier) or not look.three_d)
end

Game.NO_PARTS = "This game doesn't have the Boss Fights parts yet. Press Get this game ready in the Boss Fights window first."

-- Brings the plugin's game parts in when some are missing.
function Game.take_parts(look)
	if Game.ready(look) then
		return
	end
	local ok, why = pcall(function()
		return studio.take_own_parts({})
	end)
	if not ok then
		error(Game.NO_PARTS .. " (" .. tostring(why) .. ")", 0)
	end
	for part in pairs(look.has) do
		look.has[part] = true
	end
end

-- The player as the game has them, for the checks and practice fights: how
-- fast they walk and how much health they have, where the game says so.
function Game.player(look)
	if kept.player then
		return kept.player
	end
	local out = {}
	local node = look.players[1] and Game.node(look.players[1])
	if node then
		local _, health = Game.carries(node, "health")
		out.health = health and tonumber(health.most) or nil
		out.has_health = health ~= nil
		local ids = {}
		for id in pairs(node.behaviours or {}) do
			ids[#ids + 1] = id
		end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local settings = type(node.behaviours[id]) == "table" and node.behaviours[id].settings
			for _, word in ipairs(WALKS) do
				local speed = type(settings) == "table" and tonumber(settings[word])
				if speed and speed >= 0.5 and speed <= 40 and not out.speed then
					out.speed = speed
				end
			end
		end
	end
	kept.player = out
	return out
end

---------------------------------------------------------------------------
-- The book
---------------------------------------------------------------------------

-- The game's book as written (`raw`), as the rules read it (`book`) and
-- what is wrong with it. A game without one gets an empty one.
function Game.book()
	if kept.book then
		return kept.book
	end
	local source = Game.file(Book.PATH)
	local raw
	if source then
		local why
		raw, why = Book.parse(source)
		if not raw then
			error("The encounter book can't be read, " .. tostring(why) .. ". Put modules/encounters right, or undo the last change to it, then try again.", 0)
		end
	end
	raw = raw or Book.new()
	raw.fighters = type(raw.fighters) == "table" and raw.fighters or {}
	raw.fights = type(raw.fights) == "table" and raw.fights or {}
	local book, problems = Rules.read(raw)
	kept.book = { raw = raw, book = book, problems = problems, there = source ~= nil, source = source }
	return kept.book
end

-- The edit that writes a book, or nil when it says what it said before: a
-- book somebody laid out by hand stays as they wrote it until a value
-- changes. `book` is what the rules read in `raw`.
function Game.book_edit(raw, book)
	local text, was = Book.text(raw), kept.book
	if was and was.there and (was.source == text or #was.problems == 0 and Json.write(was.book) == Json.write(book)) then
		return nil
	end
	return { edit = "replace_module", module = Book.MODULE, source = text, language = "luau" }
end

-- Refuses a book the rules had to put right, naming the first few.
function Game.sound(raw)
	local book, problems = Rules.read(raw)
	if #problems > 0 then
		local said = {}
		for i = 1, math.min(4, #problems) do
			said[i] = problems[i].where .. " " .. problems[i].what
		end
		error(table.concat(said, "; ") .. (#problems > 4 and "; and " .. #problems - 4 .. " more" or "") .. ".", 0)
	end
	return book
end

-- Who the parts of the plugin stand on, by kind: each the index's line with
-- its `node` and the behaviour's id and settings.
function Game.placed(kind, most)
	kept.placed = kept.placed or {}
	if not kept.placed[kind] then
		local list = {}
		for i, one in ipairs(ask({ behaviour = kind, fields = { "position", "template" } })) do
			if i > (most or 60) then
				break
			end
			one.node = Game.node(one)
			one.behaviour, one.settings = Game.carries(one.node, kind)
			one.settings = one.settings or {}
			one.template = one.node ~= nil and one.node.template == true
			list[#list + 1] = one
		end
		kept.placed[kind] = list
	end
	return kept.placed[kind]
end

-- An arena and the walls, posts and lamps that were made with it. They are
-- told by their ids, so a gate of the person's own is left alone.
function Game.pieces(arena)
	local out = { arena.id }
	for _, one in ipairs(ask({ name = arena.id .. "-*", fields = {}, limit = 200 })) do
		local rest = string.sub(one.id, #arena.id + 1)
		if string.find(rest, "^%-wall%-%d+$") or string.find(rest, "^%-post%-%d+$") or string.find(rest, "^%-post%-%d+%-lamp$") then
			out[#out + 1] = one.id
		end
	end
	return out
end

-- The arena of a fight, or nil.
function Game.arena(fight)
	for _, one in ipairs(Game.placed(Game.ARENA)) do
		if one.settings.fight == fight then
			return one
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Edits
---------------------------------------------------------------------------

function Game.set(object, key, value)
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

-- Sets a place, in the shape the game's space takes.
function Game.at(look, object, x, y, z)
	return Game.set(object, "position", look.three_d and { vector3 = { x, y, z } } or { vector = { x, y } })
end

function Game.sized(look, object, x, y, z)
	return look.three_d and Game.set(object, "scale", { vector3 = { x, y, z } }) or Game.set(object, "size", { vector = { x, y } })
end

function Game.create(object, name, parent)
	return { edit = "create_object", object = object, name = name, parent = parent }
end

-- Puts a behaviour on an object, or sets the one it has: `had` is the id it
-- already goes by there.
function Game.behave(edits, object, id, kind, settings, had)
	if not had then
		edits[#edits + 1] = { edit = "attach_behaviour", object = object, behaviour = id, kind = kind }
	end
	if settings and next(settings) ~= nil then
		edits[#edits + 1] = { edit = "configure_behaviour", object = object, behaviour = had or id, settings = settings }
	end
end

-- A new id the game doesn't use, close to `word`. `taken` are ids this
-- change has already given out.
function Game.new_id(word, taken)
	word = string.gsub(string.lower(word), "[^a-z0-9]+", "-")
	word = string.gsub(string.gsub(word, "^%-+", ""), "%-+$", "")
	if word == "" or not string.find(word, "^%a") then
		word = "fighter" .. (word ~= "" and "-" .. word or "")
	end
	word = string.sub(word, 1, 40)
	local used = {}
	for _, one in ipairs(ask({ name = word .. "*", fields = {} })) do
		used[one.id] = true
	end
	local id, n = word, 1
	while used[id] or (taken and taken[id]) do
		n += 1
		id = word .. "-" .. n
	end
	if taken then
		taken[id] = true
	end
	return id
end

-- The two objects warnings and shots are copies of, where the game hasn't
-- got them yet. They stay out of play until a fighter needs one. Asked again
-- in the same change, it has already made them.
function Game.templates(edits, look, looks)
	if look.templates then
		return
	end
	look.templates = true
	if not Game.exists(Game.WARNING) then
		local id = Game.WARNING
		edits[#edits + 1] = Game.create(id, "Warning on the ground", { scene = look.scene })
		edits[#edits + 1] = Game.set(id, "template", { bool = true })
		if look.three_d then
			edits[#edits + 1] = {
				edit = "set_material", material = "boss-warning",
				definition = {
					name = "Boss warning", type = "basic", colour = "#ff5a36e6", shader = Game.SHADER, double_sided = true,
				},
			}
			edits[#edits + 1] = Game.set(id, "shape", { text = "plane" })
			edits[#edits + 1] = Game.set(id, "body", { text = "none" })
			edits[#edits + 1] = Game.set(id, "cast_shadow", { bool = false })
			edits[#edits + 1] = Game.set(id, "material", { material = "boss-warning" })
		else
			edits[#edits + 1] = Game.sized(look, id, 1, 1)
			edits[#edits + 1] = Game.set(id, "colour", { colour = "#ffffff48" })
		end
		Game.behave(edits, id, "mark", Game.MARK, looks and { look = { text = looks } } or nil)
	end
	if not Game.exists(Game.SHOT) then
		local id = Game.SHOT
		edits[#edits + 1] = Game.create(id, "Boss shot", { scene = look.scene })
		edits[#edits + 1] = Game.set(id, "template", { bool = true })
		if look.three_d then
			edits[#edits + 1] = Game.set(id, "shape", { text = "sphere" })
			edits[#edits + 1] = Game.set(id, "body", { text = "none" })
			edits[#edits + 1] = Game.set(id, "colour", { colour = "#ffd9a0ff" })
			edits[#edits + 1] = Game.sized(look, id, 0.1, 0.1, 0.1)
		else
			-- A flat game draws round warnings from it too.
			edits[#edits + 1] = Game.sized(look, id, 1, 1)
			edits[#edits + 1] = Game.set(id, "shape", { text = "ball" })
			edits[#edits + 1] = Game.set(id, "colour", { colour = "#ffffff48" })
		end
		Game.behave(edits, id, "mark", Game.MARK)
	end
end

-- The height of the ground under a place, looked for from `y` first, so a
-- roof overhead isn't taken for it, then from high above.
function Game.ground(look, x, y, z, skip)
	if look.world == "top" then
		return y
	end
	for _, from in ipairs({ y + 1.5, y + 60 }) do
		local ok, hit = pcall(function()
			return studio.cast_ray({
				from = { x = x, y = from, z = look.three_d and z or nil }, toward = { x = 0, y = -1, z = look.three_d and 0 or nil },
				reach = 120, scene = look.scene, skip = skip and { skip } or nil,
			})
		end)
		if ok and hit and hit.hit then
			return hit.point.y
		end
	end
	return nil
end

-- Health for every player without any, so a strike means something, and the
-- values the boss bar draws from.
function Game.players_ready(edits, look, with_bar)
	local gave = 0
	for _, one in ipairs(look.players) do
		local node = Game.node(one)
		if node then
			if not Game.carries(node, "health") then
				Game.behave(edits, one.id, "health", "health", { most = { int = 100 } })
				gave += 1
			end
			if with_bar and not Game.carries(node, Game.BAR) then
				Game.behave(edits, one.id, "boss_bar", Game.BAR)
			end
		end
	end
	return gave
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- What the window holds now.
function Game.window()
	local state = studio.read_panel({ part = Game.PANEL })
	return type(state) == "table" and state or {}
end

-- Shows `values` in the window and keeps the rest of what it held.
function Game.show(values)
	local state = Game.window()
	for key, value in pairs(values) do
		state[key] = value
	end
	studio.write_panel({ part = Game.PANEL, state = state })
end

-- Words given to a tool: nil when there are none.
function Game.given(value)
	if type(value) ~= "string" then
		return nil
	end
	value = string.gsub(string.gsub(value, "^%s+", ""), "%s+$", "")
	return value ~= "" and value or nil
end

-- A name as an id of the book: small letters, digits and `_`.
function Game.word(text, else_)
	local id = string.gsub(string.lower(text or ""), "[^a-z0-9]+", "_")
	id = string.gsub(string.gsub(id, "^[_%d]+", ""), "_+$", "")
	id = string.gsub(string.sub(id, 1, 20), "_+$", "")
	return id ~= "" and id or else_
end

-- An id for a new part of a map in the book.
function Game.free_word(map, word)
	local id, n = word, 1
	while map[id] do
		n += 1
		id = string.sub(word, 1, 21) .. "_" .. n
	end
	return id
end

function Game.list(words_, last)
	if #words_ < 2 then
		return words_[1] or ""
	end
	return table.concat(words_, ", ", 1, #words_ - 1) .. " " .. (last or "and") .. " " .. words_[#words_]
end

return Game
