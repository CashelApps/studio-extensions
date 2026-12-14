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

--- The edits that make sure the game has the talk control `id`.
function util.control_edits(game, id: string): { any }
	if game.has_control(id) then
		return {}
	end
	return {
		{
			edit = "set_input",
			action = id,
			definition = { label = "Talk", bindings = { "key:e", "key:enter", "pad:west" } },
		},
	}
end

return util
