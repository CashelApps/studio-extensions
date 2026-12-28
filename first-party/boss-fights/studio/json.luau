-- JSON, read and written in plain Lua: a scene's file, a book handed over
-- as JSON, and the answers every copy of the rules is held to.
local Json = {}

local ESCAPES = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

local function utf8_of(code)
	if code < 128 then
		return string.char(code)
	elseif code < 2048 then
		return string.char(192 + math.floor(code / 64), 128 + code % 64)
	elseif code < 65536 then
		return string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64)
	end
	return string.char(
		240 + math.floor(code / 262144), 128 + math.floor(code / 4096) % 64,
		128 + math.floor(code / 64) % 64, 128 + code % 64
	)
end

-- What a JSON text says, or nil and what is wrong with it. A `null` in a
-- list or an object is left out. Given `from`, it reads the one value that
-- starts there and leaves the rest be.
function Json.read(source, from)
	local at = from or 1
	local value
	local function wrong(what)
		error({ json = what .. " at letter " .. at }, 0)
	end
	local function space()
		at = string.find(source, "[^ \t\r\n]", at) or #source + 1
	end
	local function words()
		at = at + 1
		local parts = {}
		while true do
			local stop = string.find(source, '["\\]', at)
			if not stop then
				wrong("words that never end")
			end
			parts[#parts + 1] = string.sub(source, at, stop - 1)
			if string.sub(source, stop, stop) == '"' then
				at = stop + 1
				return table.concat(parts)
			end
			local letter = string.sub(source, stop + 1, stop + 1)
			if letter == "u" then
				local code = tonumber(string.sub(source, stop + 2, stop + 5), 16)
				if not code then
					wrong("a letter that isn't one")
				end
				at = stop + 6
				if code >= 55296 and code < 56320 and string.sub(source, at, at + 1) == "\\u" then
					local low = tonumber(string.sub(source, at + 2, at + 5), 16) or 56320
					code = 65536 + (code - 55296) * 1024 + (low - 56320)
					at = at + 6
				end
				parts[#parts + 1] = utf8_of(code)
			elseif ESCAPES[letter] then
				parts[#parts + 1] = ESCAPES[letter]
				at = stop + 2
			else
				wrong("a letter that isn't one")
			end
		end
	end
	value = function(depth)
		if depth > 60 then
			wrong("too many parts inside each other")
		end
		space()
		local c = string.sub(source, at, at)
		if c == "{" then
			local out = {}
			at = at + 1
			space()
			if string.sub(source, at, at) == "}" then
				at = at + 1
				return out
			end
			while true do
				space()
				if string.sub(source, at, at) ~= '"' then
					wrong("a name is missing")
				end
				local key = words()
				space()
				if string.sub(source, at, at) ~= ":" then
					wrong("a colon is missing")
				end
				at = at + 1
				out[key] = value(depth + 1)
				space()
				local after = string.sub(source, at, at)
				at = at + 1
				if after == "}" then
					return out
				elseif after ~= "," then
					at = at - 1
					wrong("a comma is missing")
				end
			end
		elseif c == "[" then
			local out, n = {}, 0
			at = at + 1
			space()
			if string.sub(source, at, at) == "]" then
				at = at + 1
				return out
			end
			while true do
				local one = value(depth + 1)
				if one ~= nil then
					n = n + 1
					out[n] = one
				end
				space()
				local after = string.sub(source, at, at)
				at = at + 1
				if after == "]" then
					return out
				elseif after ~= "," then
					at = at - 1
					wrong("a comma is missing")
				end
			end
		elseif c == '"' then
			return words()
		elseif string.sub(source, at, at + 3) == "true" then
			at = at + 4
			return true
		elseif string.sub(source, at, at + 4) == "false" then
			at = at + 5
			return false
		elseif string.sub(source, at, at + 3) == "null" then
			at = at + 4
			return nil
		end
		local number = string.match(source, "^-?%d+%.?%d*[eE]?[+-]?%d*", at)
		local n = number and tonumber(number)
		if not n then
			wrong("something that isn't JSON")
		end
		at = at + #number
		return n
	end
	local ok, answer = pcall(function()
		local out = value(1)
		space()
		if not from and at <= #source then
			wrong("more after the end")
		end
		return out
	end)
	if ok then
		return answer
	end
	return nil, type(answer) == "table" and answer.json or tostring(answer)
end

local CONTROL = { ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function quoted(s)
	s = string.gsub(s, '[%c"\\]', function(c)
		if c == '"' or c == "\\" then
			return "\\" .. c
		end
		return CONTROL[c] or string.format("\\u%04x", string.byte(c))
	end)
	return '"' .. s .. '"'
end

-- A number as short as it can be without changing it.
function Json.number(v)
	if v == math.floor(v) and math.abs(v) < 1e15 then
		return string.format("%.0f", v)
	end
	for digits = 1, 17 do
		local s = string.format("%." .. digits .. "g", v)
		if tonumber(s) == v then
			return s
		end
	end
	return string.format("%.17g", v)
end

-- A value as JSON. `order` puts the names of an object in order; without it
-- they go by letter, so the same value always writes the same text.
function Json.write(v, order, indent)
	indent = indent or ""
	if type(v) == "string" then
		return quoted(v)
	elseif type(v) == "number" then
		return Json.number(v)
	elseif type(v) == "boolean" then
		return v and "true" or "false"
	elseif type(v) ~= "table" then
		return "null"
	end
	local deeper = indent .. "  "
	local parts = {}
	if #v > 0 or next(v) == nil then
		local plain = true
		for i, one in ipairs(v) do
			plain = plain and type(one) ~= "table"
			parts[i] = Json.write(one, order, deeper)
		end
		if plain then
			return "[" .. table.concat(parts, ", ") .. "]"
		end
		return "[\n" .. deeper .. table.concat(parts, ",\n" .. deeper) .. "\n" .. indent .. "]"
	end
	local keys = {}
	for key in pairs(v) do
		keys[#keys + 1] = tostring(key)
	end
	table.sort(keys, order and function(a, b)
		local pa, pb = order[a] or 1000, order[b] or 1000
		if pa ~= pb then
			return pa < pb
		end
		return a < b
	end or nil)
	for i, key in ipairs(keys) do
		parts[i] = quoted(key) .. ": " .. Json.write(v[key], order, deeper)
	end
	return "{\n" .. deeper .. table.concat(parts, ",\n" .. deeper) .. "\n" .. indent .. "}"
end

return Json
