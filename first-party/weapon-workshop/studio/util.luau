-- Small helpers every tool of the workshop shares.

local util = {}

--- The popup's panel, whose values the tools fill in.
util.PANEL = "workshop"

--- `text` without spaces at either end.
function util.trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

--- `words` made into an id of lower-case letters, digits and _, starting
--- with a letter, at most `most` long: "Mara's Lamp!" is `maras_lamp`.
function util.snake(words: string, most: number?): string
	local id = string.lower(words)
	id = string.gsub(id, "'", "")
	id = string.gsub(id, "[^a-z0-9]+", "_")
	id = string.gsub(id, "^_+", "")
	id = string.sub(id, 1, most or 32)
	id = string.gsub(id, "_+$", "")
	if not string.match(id, "^[a-z]") then
		id = string.gsub("n_" .. id, "_+$", "")
	end
	return id
end

--- What was picked: a page's list keeps a row as `{ value, label }`, and the
--- assistant gives the value alone.
function util.picked(value: any): any
	if type(value) == "table" and type(value.value) == "string" then
		return value.value
	end
	return value
end

--- The argument `name` given as words: trimmed, or nil when empty.
function util.given(arguments, name: string): string?
	local value = util.picked(arguments[name])
	if type(value) ~= "string" then
		return nil
	end
	value = util.trim(value)
	return if value == "" then nil else value
end

--- The words of a list given as text ("long, short"), as a list or as the
--- rows picked on a page, or nil when there are none.
function util.words(value: any): { string }?
	local out = {}
	value = util.picked(value)
	if type(value) == "string" then
		for word in string.gmatch(value, "[^,;\n]+") do
			local plain = util.trim(word)
			if plain ~= "" then
				table.insert(out, plain)
			end
		end
	elseif type(value) == "table" then
		for _, item in value do
			local word = util.picked(item)
			if type(word) == "string" and util.trim(word) ~= "" then
				table.insert(out, util.trim(word))
			end
		end
	end
	return if #out > 0 then out else nil
end

--- Writes `shown` into the popup's values, keeping the rest as they are.
--- A run from the assistant has a popup too, so the person sees it there.
--- Gives why when the page wouldn't take them, and then it shows what it did.
function util.show(shown: { [string]: any }): string?
	local ok, state = pcall(studio.read_panel, { part = util.PANEL })
	if not ok or type(state) ~= "table" then
		state = studio.object()
	end
	for key, value in shown do
		state[key] = value
	end
	local took, why = pcall(studio.write_panel, { part = util.PANEL, state = state })
	return if took then nil else tostring(why)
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
function util.has(list: { any }?, value: any): boolean
	return list ~= nil and table.find(list, value) ~= nil
end

--- A copy of `value` and everything in it.
function util.copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = util.copy(item)
	end
	return out
end

--- Whether `a` and `b` hold the same, all the way down.
function util.same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, item in a do
		if not util.same(item, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

--- `words` starting with a capital.
function util.capital(words: string): string
	return string.upper(string.sub(words, 1, 1)) .. string.sub(words, 2)
end

--- "1 part" or "3 parts".
function util.count(number: number, one: string, many: string?): string
	return `{number} {if number == 1 then one else many or one .. "s"}`
end

--- The three numbers of a vector as a game's file writes one, or nil.
function util.three(value): { number }?
	if type(value) ~= "table" then
		return nil
	end
	if type(value.x) == "number" then
		return { value.x, value.y or 0, value.z or 0 }
	end
	if type(value[1]) == "number" then
		return { value[1], value[2] or 0, value[3] or 0 }
	end
	return nil
end

return util
