-- A small JSON reader for the game's own files (its scenes) and for a kit
-- the Studio hands over as text. It reads what JSON allows and nothing
-- more, and raises a plain error on anything else. Objects become tables
-- keyed by name, arrays tables from 1, and null `json.null`.

local json = {}

json.null = setmetatable({}, { __tostring = function()
	return "null"
end })

local escapes = {
	['"'] = '"',
	["\\"] = "\\",
	["/"] = "/",
	b = "\b",
	f = "\f",
	n = "\n",
	r = "\r",
	t = "\t",
}

local function fail(text, at, what)
	error(string.format("not JSON at character %d: %s", at, what), 0)
end

local function skip(text, at)
	local _, finish = string.find(text, "^[ \t\r\n]*", at)
	return finish + 1
end

local function utf8_of(code)
	if code < 0x80 then
		return string.char(code)
	end
	return utf8.char(code)
end

local read

local function read_string(text, at)
	-- `at` is just past the opening quote.
	local parts = {}
	local start = at
	while true do
		local stop = string.find(text, '["\\%z\1-\31]', at)
		if not stop then
			fail(text, start, "a string with no end")
		end
		table.insert(parts, string.sub(text, at, stop - 1))
		if string.byte(text, stop) < 32 then
			fail(text, stop, "an unescaped control character")
		elseif string.sub(text, stop, stop) == '"' then
			return table.concat(parts), stop + 1
		end
		local kind = string.sub(text, stop + 1, stop + 1)
		if kind == "u" then
			local hex = string.sub(text, stop + 2, stop + 5)
			local code = tonumber(hex, 16)
			if not code or not string.match(hex, "^%x%x%x%x$") then
				fail(text, stop, "a bad \\u escape")
			end
			local after = stop + 6
			if code >= 0xD800 and code <= 0xDBFF and string.sub(text, after, after + 1) == "\\u" then
				local low = tonumber(string.sub(text, after + 2, after + 5), 16)
				if low and low >= 0xDC00 and low <= 0xDFFF then
					code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
					after += 6
				end
			end
			if code >= 0xD800 and code <= 0xDFFF then
				fail(text, stop, "a Unicode surrogate without its pair")
			end
			table.insert(parts, utf8_of(code))
			at = after
		else
			local plain = escapes[kind]
			if not plain then
				fail(text, stop, "a bad escape")
			end
			table.insert(parts, plain)
			at = stop + 2
		end
	end
end

function read(text, at, depth)
	if depth > 200 then
		fail(text, at, "nested too deep")
	end
	at = skip(text, at)
	local c = string.sub(text, at, at)
	if c == "{" then
		local object = {}
		at = skip(text, at + 1)
		if string.sub(text, at, at) == "}" then
			return object, at + 1
		end
		while true do
			if string.sub(text, at, at) ~= '"' then
				fail(text, at, "a name in quotes")
			end
			local key
			key, at = read_string(text, at + 1)
			if object[key] ~= nil then
				fail(text, at, "a duplicate key")
			end
			at = skip(text, at)
			if string.sub(text, at, at) ~= ":" then
				fail(text, at, "a colon")
			end
			object[key], at = read(text, at + 1, depth + 1)
			at = skip(text, at)
			local next_c = string.sub(text, at, at)
			if next_c == "}" then
				return object, at + 1
			elseif next_c ~= "," then
				fail(text, at, "a comma or }")
			end
			at = skip(text, at + 1)
		end
	elseif c == "[" then
		local list = {}
		at = skip(text, at + 1)
		if string.sub(text, at, at) == "]" then
			return list, at + 1
		end
		while true do
			local value
			value, at = read(text, at, depth + 1)
			table.insert(list, value)
			at = skip(text, at)
			local next_c = string.sub(text, at, at)
			if next_c == "]" then
				return list, at + 1
			elseif next_c ~= "," then
				fail(text, at, "a comma or ]")
			end
			at += 1
		end
	elseif c == '"' then
		return read_string(text, at + 1)
	elseif string.sub(text, at, at + 3) == "true" then
		return true, at + 4
	elseif string.sub(text, at, at + 4) == "false" then
		return false, at + 5
	elseif string.sub(text, at, at + 3) == "null" then
		return json.null, at + 4
	else
		local whole = string.match(text, "^-?%d+", at)
		if not whole then
			fail(text, at, "a value")
		end
		if string.match(whole, "^-?0%d") then
			fail(text, at, "a leading zero")
		end
		local after = at + #whole
		if string.sub(text, after, after) == "." then
			local fraction = string.match(text, "^%.%d+", after)
			if not fraction then
				fail(text, after, "a missing fraction")
			end
			after += #fraction
		end
		if string.match(text, "^[eE]", after) then
			local exponent = string.match(text, "^[eE][+-]?%d+", after)
			if not exponent then
				fail(text, after, "a missing exponent")
			end
			after += #exponent
		end
		local value = tonumber(string.sub(text, at, after - 1))
		if not value or math.abs(value) == math.huge then
			fail(text, at, "a number outside the supported range")
		end
		return value, after
	end
end

--- Reads `text` as one JSON value.
function json.decode(text: string): any
	local value, at = read(text, 1, 0)
	at = skip(text, at)
	if at <= #text then
		fail(text, at, "more after the value")
	end
	return value
end

local quoted = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local function quote(text)
	return '"' .. string.gsub(text, '[%z\1-\31"\\]', function(letter)
		return quoted[letter] or string.format("\\u%04x", string.byte(letter))
	end) .. '"'
end

--- `value` as JSON over several lines. `order` puts an object's names in
--- order: it is handed two of them and says whether the first goes first.
--- A table with a first item is a list, and an empty one an object.
function json.encode(value: any, order: (string, string) -> boolean, deep: string?): string
	local kind, deep = type(value), deep or ""
	if value == nil or value == json.null then
		return "null"
	elseif kind == "string" then
		return quote(value)
	elseif kind == "number" then
		return if value == math.floor(value) and math.abs(value) < 1e15
			then string.format("%d", value)
			else string.format("%.10g", value)
	elseif kind ~= "table" then
		return tostring(value)
	end
	local inner, out = deep .. "  ", {}
	if value[1] ~= nil then
		for _, item in value do
			table.insert(out, inner .. json.encode(item, order, inner))
		end
		return "[\n" .. table.concat(out, ",\n") .. "\n" .. deep .. "]"
	end
	local names = {}
	for name in value do
		table.insert(names, name)
	end
	if #names == 0 then
		return "{}"
	end
	table.sort(names, order)
	for _, name in names do
		table.insert(out, inner .. quote(name) .. ": " .. json.encode(value[name], order, inner))
	end
	return "{\n" .. table.concat(out, ",\n") .. "\n" .. deep .. "}"
end

return json
