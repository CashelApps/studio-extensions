-- Reading a piece of the game's own files: JSON from a place in some text.
-- It answers nothing, rather than stopping, for text that is cut short, so
-- whoever reads can fetch the rest and ask again.
local Json = {}

local NAMED = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

-- A word in quotes that starts at `at`, and where it ends.
local function word(text: string, at: number): (string?, number?)
	local parts = {}
	local i = at + 1
	while true do
		local stop = string.find(text, '["\\]', i)
		if not stop then
			return nil
		end
		table.insert(parts, string.sub(text, i, stop - 1))
		if string.sub(text, stop, stop) == '"' then
			return table.concat(parts), stop + 1
		end
		local after = string.sub(text, stop + 1, stop + 1)
		if after == "u" then
			local code = tonumber(string.sub(text, stop + 2, stop + 5), 16)
			if not code then
				return nil
			end
			i = stop + 6
			if code >= 0xD800 and code <= 0xDBFF and string.sub(text, i, i + 1) == "\\u" then
				local low = tonumber(string.sub(text, i + 2, i + 5), 16)
				if low and low >= 0xDC00 and low <= 0xDFFF then
					code = 0x10000 + (code - 0xD800) * 0x400 + low - 0xDC00
					i += 6
				end
			end
			if code >= 0xD800 and code <= 0xDFFF then
				return nil
			end
			table.insert(parts, utf8.char(code))
		else
			table.insert(parts, NAMED[after] or after)
			i = stop + 2
		end
	end
end

-- The value that starts at or after `at`, and the place just past it. The
-- place is nil when the text doesn't hold the whole of it. `null` is nil.
function Json.read(text: string, at: number, depth: number?): (any, number?)
	local deep = (depth or 0) + 1
	if deep > 200 then
		return nil
	end
	at = string.find(text, "%S", at) or #text + 1
	local c = string.sub(text, at, at)
	if c == '"' then
		return word(text, at)
	elseif c == "{" or c == "[" then
		local out = {}
		local close = if c == "{" then "}" else "]"
		at = string.find(text, "%S", at + 1) or #text + 1
		if string.sub(text, at, at) == close then
			return out, at + 1
		end
		local n = 0
		while true do
			n += 1
			local key: any = n
			if c == "{" then
				at = string.find(text, "%S", at) or #text + 1
				if string.sub(text, at, at) ~= '"' then
					return nil
				end
				local past
				key, past = word(text, at)
				at = past and string.find(text, "%S", past) or #text + 1
				if string.sub(text, at, at) ~= ":" then
					return nil
				end
				at += 1
			end
			local value, past = Json.read(text, at, deep)
			if not past then
				return nil
			end
			out[key] = value
			at = string.find(text, "%S", past) or #text + 1
			local mark = string.sub(text, at, at)
			at += 1
			if mark == close then
				return out, at
			elseif mark ~= "," then
				return nil
			end
		end
	elseif string.sub(text, at, at + 3) == "true" then
		return true, at + 4
	elseif string.sub(text, at, at + 4) == "false" then
		return false, at + 5
	elseif string.sub(text, at, at + 3) == "null" then
		return nil, at + 4
	end
	local number = string.match(text, "^-?[%d%.eE+-]+", at)
	local value = number and tonumber(number)
	if not value then
		return nil
	end
	return value, at + #number
end

return Json
