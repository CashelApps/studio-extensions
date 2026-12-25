-- Small helpers every tool of the kit shares.

local util = {}

--- `text` without spaces at either end.
function util.trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

--- `text`'s lines, without their line ends.
function util.lines(text: string): { string }
	local out = {}
	text = string.gsub(text, "\r\n?", "\n")
	for line in string.gmatch(text .. "\n", "(.-)\n") do
		table.insert(out, line)
	end
	if #out > 0 and out[#out] == "" and string.sub(text, -1) == "\n" then
		table.remove(out)
	end
	return out
end

--- `words` made into an id of lower-case letters, digits and _, starting
--- with a letter, at most `most` long: "Mara's Lamp!" is `maras_lamp`.
function util.snake(words: string, most: number?): string
	local id = string.lower(words)
	id = string.gsub(id, "'", "")
	id = string.gsub(id, "[^a-z0-9]+", "_")
	id = string.gsub(id, "^_+", "")
	id = string.gsub(id, "_+$", "")
	if id == "" or not string.match(id, "^[a-z]") then
		id = "q_" .. id
		id = string.gsub(id, "_+$", "")
	end
	return string.sub(id, 1, most or 40)
end

--- Whether `id` names a game object, dialogue or mission: letters,
--- digits, _ and -, 1 to 64 of them.
function util.is_id(id: any): boolean
	return type(id) == "string" and string.match(id, "^[A-Za-z0-9_%-]+$") ~= nil and #id <= 64
end

--- The argument `name` given as words: trimmed, or nil when empty.
function util.given(arguments, name: string): string?
	local value = arguments[name]
	if type(value) ~= "string" then
		return nil
	end
	value = util.trim(value)
	if value == "" then
		return nil
	end
	return value
end

--- Writes `shown` into the popup's values, keeping the rest as they are.
--- A run from the assistant has a popup too, so the person sees it there.
function util.show(shown: { [string]: any })
	local ok, state = pcall(studio.read_panel, { part = "kit" })
	if not ok or type(state) ~= "table" then
		state = studio.object()
	end
	for key, value in shown do
		state[key] = value
	end
	pcall(studio.write_panel, { part = "kit", state = state })
end

--- Puts the popup's number `key` one on, for what follows a press.
function util.next(key: string)
	local ok, state = pcall(studio.read_panel, { part = "kit" })
	local at = if ok and type(state) == "table" then state[key] else nil
	util.show({ [key] = if type(at) == "number" then at % 1000000 + 1 else 1 })
end

--- `text` cut to `most` characters, with … when cut.
function util.cut(text: string, most: number): string
	if utf8.len(text) and utf8.len(text) <= most then
		return text
	end
	local stop = utf8.offset(text, most) or most
	return string.sub(text, 1, stop - 1) .. "…"
end

--- `list` joined as words: "a", "a and b", "a, b and c".
function util.join(list: { string }): string
	if #list == 0 then
		return ""
	elseif #list == 1 then
		return list[1]
	end
	return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

--- Whether `list` holds `value`.
function util.has(list: { any }, value: any): boolean
	for _, item in list do
		if item == value then
			return true
		end
	end
	return false
end

--- Every control the game's own inputs use, such as `key:e`.
function util.used_controls(game): { [string]: boolean }
	local used = {}
	local function look(value: any)
		if type(value) == "string" then
			used[string.lower(value)] = true
		elseif type(value) == "table" then
			for _, one in value do
				look(one)
			end
		end
	end
	look(game.main().inputs)
	return used
end

--- The first of `list` that isn't in `used`.
function util.first_free(list: { string }, used: { [string]: boolean }): string?
	for _, one in list do
		if not used[one] then
			return one
		end
	end
	return nil
end

-- What Talk may be pressed with, the likeliest first, and a gamepad's
-- buttons as a player reads them. The pad's East is left to go back.
local TALK_KEYS = { "key:e", "key:f", "key:t", "key:g", "key:r", "key:x", "key:c" }
local TALK_PADS = {
	"pad:west",
	"pad:north",
	"pad:left_bumper",
	"pad:right_bumper",
	"pad:right_stick",
	"pad:left_stick",
}
local PADS = {
	["pad:west"] = "a gamepad's X button",
	["pad:north"] = "a gamepad's Y button",
	["pad:left_bumper"] = "a gamepad's left bumper",
	["pad:right_bumper"] = "a gamepad's right bumper",
	["pad:right_stick"] = "a gamepad's right stick, pressed in",
	["pad:left_stick"] = "a gamepad's left stick, pressed in",
}

--- The edits that make sure the game has the talk control `id`, on keys
--- the game leaves free, and what presses it in words when it is new.
function util.control_edits(game, id: string): ({ any }, string?)
	if game.has_control(id) then
		return {}, nil
	end
	local used = util.used_controls(game)
	local key = util.first_free(TALK_KEYS, used) or TALK_KEYS[1]
	local pad = util.first_free(TALK_PADS, used) or TALK_PADS[1]
	local bindings = { key }
	local said = string.upper(string.sub(key, 5))
	if not used["key:enter"] then
		table.insert(bindings, "key:enter")
		said ..= ", Enter"
	end
	table.insert(bindings, pad)
	return {
		{ edit = "set_input", action = id, definition = { label = "Talk", bindings = bindings } },
	},
		said .. " or " .. PADS[pad]
end

return util
