-- What the camera kit's Studio tools share: reading the game's shots,
-- cameras and players through the Studio's own questions, and a small
-- JSON reader for the object blocks of the game's scene files. Each tool
-- requires it with require("./shared").

local kit = {}

kit.SHOT = "cashel.camera_kit.shot"
kit.DIRECTOR = "cashel.camera_kit.director"
kit.PANEL = "camera"

-- The Camera Kit's game parts, as files of a game that took them.
local PART_FILES = {
	"behaviours/" .. kit.SHOT .. ".json",
	"behaviours/" .. kit.DIRECTOR .. ".json",
}

kit.NO_PARTS = "This game hasn't taken the Camera Kit's game parts yet: take them from the game's Plugins list (or the assistant's take_plugin_parts with plugin cashel.camera-kit), then press again."

-- Reads one JSON value from `text`. Enough for the game's own files:
-- objects, lists, words, numbers, true, false and null (nil).
function kit.decode(text)
	local i = 1
	local function skip()
		i = string.find(text, "[^ \t\r\n]", i) or (#text + 1)
	end
	local function word()
		local out = {}
		i += 1
		while true do
			local j = string.find(text, '["\\]', i)
			if not j then
				error("a word in the file never ends", 0)
			end
			table.insert(out, string.sub(text, i, j - 1))
			if string.sub(text, j, j) == '"' then
				i = j + 1
				return table.concat(out)
			end
			local e = string.sub(text, j + 1, j + 1)
			if e == "u" then
				local code = tonumber(string.sub(text, j + 2, j + 5), 16) or 63
				table.insert(out, utf8.char(code))
				i = j + 6
			else
				local named = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
				table.insert(out, named[e] or e)
				i = j + 2
			end
		end
	end
	local value
	function value()
		skip()
		local c = string.sub(text, i, i)
		if c == "{" then
			local t = {}
			i += 1
			skip()
			if string.sub(text, i, i) == "}" then
				i += 1
				return t
			end
			while true do
				skip()
				local k = word()
				skip()
				i += 1 -- the colon
				t[k] = value()
				skip()
				local d = string.sub(text, i, i)
				i += 1
				if d == "}" then
					return t
				end
			end
		elseif c == "[" then
			local t = {}
			i += 1
			skip()
			if string.sub(text, i, i) == "]" then
				i += 1
				return t
			end
			while true do
				table.insert(t, value())
				skip()
				local d = string.sub(text, i, i)
				i += 1
				if d == "]" then
					return t
				end
			end
		elseif c == '"' then
			return word()
		elseif string.sub(text, i, i + 3) == "true" then
			i += 4
			return true
		elseif string.sub(text, i, i + 4) == "false" then
			i += 5
			return false
		elseif string.sub(text, i, i + 3) == "null" then
			i += 4
			return nil
		end
		local j = string.find(text, "[^%d%.eE%+%-]", i) or (#text + 1)
		local n = tonumber(string.sub(text, i, j - 1))
		if n == nil then
			error("the file has something that isn't JSON at " .. i, 0)
		end
		i = j
		return n
	end
	return value()
end

-- The JSON object that starts at the `{` at `from` in `text`, as text,
-- or nil when it runs past what was read.
local function block(text, from)
	local depth, i = 0, from
	while i <= #text do
		local j = string.find(text, '[{}"]', i)
		if not j then
			return nil
		end
		local c = string.sub(text, j, j)
		if c == '"' then
			-- Skip the word, and any \" inside it.
			local k = j + 1
			while true do
				local q = string.find(text, '["\\]', k)
				if not q then
					return nil
				end
				if string.sub(text, q, q) == "\\" then
					k = q + 2
				else
					k = q + 1
					break
				end
			end
			i = k
		elseif c == "{" then
			depth += 1
			i = j + 1
		else
			depth -= 1
			i = j + 1
			if depth == 0 then
				return string.sub(text, from, j)
			end
		end
	end
	return nil
end

-- Every object `ask` matches, one line each, following the answer's
-- pages: `query_game`'s `objects` with `group` false.
function kit.lines(ask)
	local out = {}
	ask.ask = "objects"
	ask.group = false
	ask.limit = 200
	for _ = 1, 20 do
		local answer = studio.query_game(ask)
		for _, line in answer.objects or {} do
			table.insert(out, line)
		end
		if not answer.next then
			break
		end
		ask.cursor = answer.next
	end
	return out
end

-- One object line of `query_game`, read: id, name, where it is written,
-- its scene and holder, and its position when the line shows it.
function kit.line(line)
	local id = string.match(line, "^(%S+)")
	local name = string.match(line, '^%S+ %("(.-)"%)') or id
	local file, at = string.match(line, " (%S+%.json):(%d+)")
	local scene = string.match(line, " in scene ([%w_%-]+)")
	local under = string.match(line, " under ([%w_%-]+)")
	local x, y, z = string.match(line, "position %(([-%d%.e]+), ([-%d%.e]+), ([-%d%.e]+)%)")
	local position = nil
	if x then
		position = { tonumber(x), tonumber(y), tonumber(z) }
	else
		local px, py = string.match(line, "position %(([-%d%.e]+), ([-%d%.e]+)%)")
		if px then
			position = { tonumber(px), tonumber(py), 0 }
		end
	end
	return {
		id = id,
		name = name,
		file = file,
		at = at and tonumber(at),
		scene = scene,
		under = under,
		position = position,
	}
end

-- The object `found` (a read `kit.line`) as its scene file writes it, or
-- nil when it can't be read whole.
function kit.object(found)
	if not found.file or not found.at then
		return nil
	end
	local from = math.max(1, found.at - 2)
	local read = studio.read_game_file({ path = found.file, offset = from, limit = 400 })
	local text = read.content or ""
	local mark = string.find(text, '"id"%s*:%s*"' .. string.gsub(found.id, "%p", "%%%0") .. '"')
	if not mark then
		return nil
	end
	local open = nil
	for i = mark, 1, -1 do
		if string.sub(text, i, i) == "{" then
			open = i
			break
		end
	end
	if not open then
		return nil
	end
	local whole = block(text, open)
	if not whole then
		return nil
	end
	local ok, object = pcall(kit.decode, whole)
	if ok then
		return object
	end
	return nil
end

-- The attached behaviour of kind `kind` on `object` (a decoded object):
-- its id and settings, or nil.
function kit.behaviour(object, kind)
	for id, b in (object and object.behaviours) or {} do
		if b.type == kind then
			return id, b.settings or {}
		end
	end
	return nil, nil
end

-- Whether the game took the Camera Kit's game parts.
function kit.has_parts()
	local files = studio.list_game_files({}).files or {}
	local found = 0
	for _, f in files do
		for _, want in PART_FILES do
			if f.path == want then
				found += 1
			end
		end
	end
	return found == #PART_FILES
end

-- "3d" or "2d": the game's space.
function kit.space()
	local read = studio.read_game_file({ path = "game.json", limit = 40 })
	return string.match(read.content or "", '"space"%s*:%s*"(%w+)"') or "2d"
end

-- Every camera shot in the game, each a read line with its decoded
-- `object`, its behaviour's id and its settings.
function kit.shots()
	local out = {}
	for _, line in kit.lines({ behaviour = kit.SHOT, fields = { "position" } }) do
		local found = kit.line(line)
		found.object = kit.object(found)
		found.behaviour, found.settings = kit.behaviour(found.object, kit.SHOT)
		found.settings = found.settings or {}
		local state = found.object and found.object.state and found.object.state.camera_shot
		found.on = not (state and state.on == false)
		found.boost = state and tonumber(state.boost) or 0
		table.insert(out, found)
	end
	return out
end

-- Objects with `condition`, such as "camera = true", as read lines.
function kit.where(condition)
	local out = {}
	for _, line in kit.lines({ settings = { condition }, fields = { "position" } }) do
		table.insert(out, kit.line(line))
	end
	return out
end

-- Objects carrying the behaviour `kind`, as read lines.
function kit.carrying(kind)
	local out = {}
	for _, line in kit.lines({ behaviour = kind, fields = { "position" } }) do
		table.insert(out, kit.line(line))
	end
	return out
end

-- The words of `text`, split on spaces.
function kit.words(text)
	if text ~= nil and type(text) ~= "string" then
		error("Give the object ids as text with spaces between them.", 0)
	end
	local out = {}
	for w in string.gmatch(text or "", "%S+") do
		table.insert(out, w)
	end
	return out
end

-- A looping rail may start and finish at the same post, but must reach
-- another post along the way.
function kit.has_span(rail)
	for i = 2, #rail do
		if rail[i] ~= rail[1] then
			return true
		end
	end
	return false
end

-- Keeps `values` in the popup's panel, beside what the person set.
function kit.show(values)
	local ok, state = pcall(studio.read_panel, { part = kit.PANEL })
	if not ok or type(state) ~= "table" then
		state = {}
	end
	for k, v in values do
		state[k] = v
	end
	pcall(studio.write_panel, { part = kit.PANEL, state = state })
end

return kit
