-- What the Behaviour trees tools share: the tree reader the game's tree
-- brain uses (so a tree the popup passes is the tree the game plays), and
-- reading the game for the object, its players and its world.
local Trees = require("game/trees")

local Common = {}
Common.Trees = Trees
-- The behaviours the plugin's game parts become.
Common.BRAIN = "cashel.behaviour_trees.ai"
Common.SHOT = "cashel.behaviour_trees.shot"
-- The id the tools give the tree brain on an object.
Common.ATTACHED = "brain"

-- One object's line from the game's index, with the fields asked for,
-- or nil when the game has no such object.
local function object_line(id, fields)
	local answer = studio.query_game({ ask = "objects", name = id .. "*", fields = fields, group = false, limit = 200 })
	for _, line in answer.objects or answer.groups or {} do
		local first = string.match(line, "^(%S+)")
		if first == id then
			return line
		end
	end
	return nil
end
Common.object_line = object_line

-- The numbers of an index line's `position (x, y[, z])`, and whether it
-- has a depth.
local function position_in(line)
	local inside = string.match(line, "position %(([^%)]*)%)")
	if not inside then
		return nil
	end
	local numbers = {}
	for part in string.gmatch(inside, "[^,%s]+") do
		table.insert(numbers, tonumber(part) or 0)
	end
	return numbers[1] or 0, numbers[2] or 0, numbers[3] or 0, #numbers >= 3
end

-- What the tools need to know of the game: its first scene, whether it
-- is 3D, its first player, and whether the tree brain is in it yet.
function Common.outline()
	local read = studio.read_game({})
	local first_scene = read.scenes and read.scenes[1]
	local has_brain = false
	for _, file in studio.list_game_files({}).files or {} do
		if file.path == `behaviours/{Common.BRAIN}.json` then
			has_brain = true
		end
	end
	local space = studio.read_game_file({ path = "game.json", limit = 60 }).content or ""
	local three_d = string.find(space, '"space"%s*:%s*"3d"') ~= nil
	local answer = studio.query_game({ ask = "objects", fields = { "position", "player" }, group = false, limit = 200 })
	local player, seat, player_scene
	for _, line in answer.objects or answer.groups or {} do
		local _, _, _, deep = position_in(line)
		three_d = three_d or deep == true
		local id = string.match(line, "^(%S+)")
		local n = tonumber(string.match(line, "player (%d+)"))
		if id and n and n > 0 and (seat == nil or n < seat) then
			player, seat = id, n
			player_scene = string.match(line, " scenes/([%w_%-]+)%.json:%d+")
		end
	end
	return {
		scene = player_scene or (first_scene and first_scene.id or nil),
		three_d = three_d,
		player = player,
		has_brain = has_brain,
	}
end

-- Where an object stands, or nil when the game has no such object.
function Common.position_of(id)
	local line = object_line(id, { "position" })
	if not line then
		return nil
	end
	local x, y, z = position_in(line)
	return x or 0, y or 0, z or 0
end

-- Whether the game has an object with this id.
function Common.exists(id)
	return object_line(id, {}) ~= nil
end

---------------------------------------------------------------------------
-- Reading an object's behaviours from its scene file
---------------------------------------------------------------------------

-- Reads one JSON value of `text` from `at`: the value and where it ends,
-- or nil when it doesn't read (a scene file cut short, say).
local function json_value(text, at, depth)
	depth = depth or 0
	if depth > 200 then
		return nil
	end
	at = string.find(text, "%S", at) or #text + 1
	local c = string.sub(text, at, at)
	if c == "{" then
		local out = {}
		at += 1
		at = string.find(text, "%S", at) or #text + 1
		if string.sub(text, at, at) == "}" then
			return out, at + 1
		end
		while true do
			local key
			key, at = json_value(text, at, depth + 1)
			if type(key) ~= "string" then
				return nil
			end
			at = string.find(text, "%S", at) or #text + 1
			if string.sub(text, at, at) ~= ":" then
				return nil
			end
			local value
			value, at = json_value(text, at + 1, depth + 1)
			if at == nil then
				return nil
			end
			out[key] = value
			at = string.find(text, "%S", at) or #text + 1
			local sep = string.sub(text, at, at)
			if sep == "}" then
				return out, at + 1
			elseif sep ~= "," then
				return nil
			end
			at += 1
		end
	elseif c == "[" then
		local out = {}
		at += 1
		at = string.find(text, "%S", at) or #text + 1
		if string.sub(text, at, at) == "]" then
			return out, at + 1
		end
		while true do
			local value
			value, at = json_value(text, at, depth + 1)
			if at == nil then
				return nil
			end
			table.insert(out, value)
			at = string.find(text, "%S", at) or #text + 1
			local sep = string.sub(text, at, at)
			if sep == "]" then
				return out, at + 1
			elseif sep ~= "," then
				return nil
			end
			at += 1
		end
	elseif c == '"' then
		local parts = {}
		local i = at + 1
		while i <= #text do
			local ch = string.sub(text, i, i)
			if ch == '"' then
				return table.concat(parts), i + 1
			elseif ch == "\\" then
				local e = string.sub(text, i + 1, i + 1)
				if e == "n" then
					table.insert(parts, "\n")
				elseif e == "t" then
					table.insert(parts, "\t")
				elseif e == "u" then
					local code = tonumber(string.sub(text, i + 2, i + 5), 16)
					if not code then
						return nil
					end
					if code >= 0xD800 and code <= 0xDBFF and string.sub(text, i + 6, i + 7) == "\\u" then
						local low = tonumber(string.sub(text, i + 8, i + 11), 16)
						if low and low >= 0xDC00 and low <= 0xDFFF then
							code = 0x10000 + (code - 0xD800) * 0x400 + low - 0xDC00
							i += 6
						end
					end
					if code < 0 or (code >= 0xD800 and code <= 0xDFFF) then
						return nil
					end
					table.insert(parts, utf8.char(code))
					i += 4
				else
					table.insert(parts, e)
				end
				i += 2
			else
				table.insert(parts, ch)
				i += 1
			end
		end
		return nil
	elseif string.sub(text, at, at + 3) == "true" then
		return true, at + 4
	elseif string.sub(text, at, at + 4) == "false" then
		return false, at + 5
	elseif string.sub(text, at, at + 3) == "null" then
		return nil, at + 4
	end
	local number = string.match(text, "^-?[%d%.eE+-]+", at)
	if number then
		return tonumber(number), at + #number
	end
	return nil
end

-- The tree brain on `object`: `{id, settings}` with the settings it sets
-- for itself, or nil when it carries none. A second return is false when
-- the game has no such object.
function Common.brain_of(object)
	local line = object_line(object, { "behaviours" })
	if not line then
		return nil, false
	end
	if not string.find(line, Common.BRAIN, 1, true) then
		return nil, true
	end
	-- The index already says a brain is present. If the scene is cut
	-- short, attaching a second one could overwrite someone else's work.
	local unreadable = "Couldn't read the existing tree brain on " .. object .. ". Check the object in its scene before changing it."
	local path, at = string.match(line, " (scenes/%S+%.json):(%d+)")
	if not path then
		error(unreadable, 0)
	end
	-- The index points at the object's id line, inside its `{`.
	local file = studio.read_game_file({ path = path, offset = math.max(1, tonumber(at) - 1), limit = 2000 })
	local text = file.content or ""
	local open = string.find(text, "{", 1, true)
	local node = open and json_value(text, open)
	if type(node) ~= "table" or node.id ~= object or type(node.behaviours) ~= "table" then
		error(unreadable, 0)
	end
	for id, behaviour in node.behaviours do
		if type(behaviour) == "table" and behaviour.type == Common.BRAIN then
			return { id = id, settings = type(behaviour.settings) == "table" and behaviour.settings or {} }, true
		end
	end
	error(unreadable, 0)
end

-- The edits that give `object` the tree brain with `settings`, attaching
-- it first unless it carries one already.
function Common.brain_edits(object, settings, attached)
	local edits = {}
	if not attached then
		table.insert(edits, { edit = "attach_behaviour", object = object, behaviour = Common.ATTACHED, kind = Common.BRAIN })
	end
	table.insert(edits, {
		edit = "configure_behaviour",
		object = object,
		behaviour = attached or Common.ATTACHED,
		settings = settings,
	})
	return edits
end

-- Brings the plugin's game parts into the game when they are not there
-- yet, through the Studio's own call where this Studio has it.
function Common.take_parts(outline)
	if outline.has_brain then
		return true
	end
	-- A Studio without the call refuses even the asking, so ask safely.
	local has, take = pcall(function()
		return studio.take_own_parts
	end)
	if has and type(take) == "function" then
		return (pcall(take, {}))
	end
	return false
end

Common.NO_PARTS = "This game doesn't have the tree brain yet. Take the Behaviour trees plugin's parts into it first (Customize, Behaviour trees, Take its parts), then press again."

-- Shows `values` in the popup, keeping what the person set there: a
-- panel's write sets all of its state, so the rest is read back first.
function Common.show(values)
	local state = studio.read_panel({ part = "trees" })
	if type(state) ~= "table" then
		state = {}
	end
	for key, value in values do
		state[key] = value
	end
	studio.write_panel({ part = "trees", state = state })
end

-- Words a panel's banner shows.
function Common.said(status, title, more)
	return { status = status, title = title, description = more or "" }
end

return Common
