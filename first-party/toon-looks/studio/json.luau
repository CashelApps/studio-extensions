-- Reads JSON text, such as a game file read_game_file hands back, into
-- Luau tables. An empty object becomes studio.object(), so writing it back
-- to the Studio keeps it an object; null is left out, as Luau has no nil
-- inside a table.
local json = {}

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
	error(string.format("JSON at byte %d: %s", at, what), 0)
end

local function skip(text, at)
	return (string.find(text, "[^ \t\r\n]", at)) or (#text + 1)
end

local value

local function read_string(text, at)
	-- `at` is the opening quote.
	local parts = {}
	local i = at + 1
	while true do
		local stop = string.find(text, '["\\]', i)
		if not stop then
			fail(text, at, "a string never ends")
		end
		table.insert(parts, string.sub(text, i, stop - 1))
		if string.byte(text, stop) == 34 then
			return table.concat(parts), stop + 1
		end
		local kind = string.sub(text, stop + 1, stop + 1)
		if kind == "u" then
			local hex = string.sub(text, stop + 2, stop + 5)
			local code = tonumber(hex, 16)
			if not code then
				fail(text, stop, "a \\u escape needs four hex digits")
			end
			local after = stop + 6
			-- A pair of surrogates is one character.
			if code >= 0xD800 and code <= 0xDBFF and string.sub(text, after, after + 1) == "\\u" then
				local low = tonumber(string.sub(text, after + 2, after + 5), 16)
				if low and low >= 0xDC00 and low <= 0xDFFF then
					code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
					after += 6
				end
			end
			table.insert(parts, utf8.char(code))
			i = after
		else
			local plain = escapes[kind]
			if not plain then
				fail(text, stop, "an unknown escape")
			end
			table.insert(parts, plain)
			i = stop + 2
		end
	end
end

local function read_number(text, at)
	local number = string.match(text, "^-?%d+%.?%d*[eE]?[-+]?%d*", at)
	local read = number and tonumber(number)
	if not read then
		fail(text, at, "not a number")
	end
	return read, at + #number
end

function value(text, at)
	at = skip(text, at)
	local c = string.sub(text, at, at)
	if c == "{" then
		local out = {}
		at = skip(text, at + 1)
		if string.sub(text, at, at) == "}" then
			return studio.object(), at + 1
		end
		while true do
			at = skip(text, at)
			if string.sub(text, at, at) ~= '"' then
				fail(text, at, "an object's key is a string")
			end
			local key
			key, at = read_string(text, at)
			at = skip(text, at)
			if string.sub(text, at, at) ~= ":" then
				fail(text, at, "a key is followed by :")
			end
			local item
			item, at = value(text, at + 1)
			out[key] = item
			at = skip(text, at)
			local next_char = string.sub(text, at, at)
			if next_char == "}" then
				return out, at + 1
			elseif next_char ~= "," then
				fail(text, at, "an object's items are split by ,")
			end
			at += 1
		end
	elseif c == "[" then
		local out = {}
		at = skip(text, at + 1)
		if string.sub(text, at, at) == "]" then
			return out, at + 1
		end
		while true do
			local item
			item, at = value(text, at)
			table.insert(out, item)
			at = skip(text, at)
			local next_char = string.sub(text, at, at)
			if next_char == "]" then
				return out, at + 1
			elseif next_char ~= "," then
				fail(text, at, "a list's items are split by ,")
			end
			at += 1
		end
	elseif c == '"' then
		return read_string(text, at)
	elseif string.sub(text, at, at + 3) == "true" then
		return true, at + 4
	elseif string.sub(text, at, at + 4) == "false" then
		return false, at + 5
	elseif string.sub(text, at, at + 3) == "null" then
		return nil, at + 4
	end
	return read_number(text, at)
end

-- The value `text` holds.
function json.decode(text: string)
	local read, at = value(text, 1)
	at = skip(text, at)
	if at <= #text then
		fail(text, at, "more after the value")
	end
	return read
end

-- One whole game file, read page by page.
function json.read_file(path: string)
	local pages = {}
	local offset = 1
	for _ = 1, 4096 do
		local page = studio.read_game_file({ path = path, offset = offset })
		table.insert(pages, page.content)
		if not page.next_offset then
			local ok, read = pcall(json.decode, table.concat(pages, "\n"))
			if not ok then
				error("Toon Looks couldn't read " .. path .. " (" .. tostring(read) .. "). A line over 44 KB can't be read whole: split it into shorter lines.", 0)
			end
			return read
		end
		offset = page.next_offset
	end
	error(path .. " is too long for Toon Looks to read.", 0)
end

return json
