-- The kit as the game keeps it: one script module, `modules/weapon-kit.luau`,
-- that gives back plain values. Its page in the Studio writes it in the same
-- order every time, so a change shows as the lines it changed, and reads it
-- back without running it, so what a person wrote there by hand is kept too.
-- The same order writes the kit as JSON for another game or engine.

local json = require("./json")

local kit_file = {
	--- The module's id in the game.
	ID = "weapon-kit",
}

local HEAD = [[-- The game's weapons: every weapon, slot, part, finish and ready-made build of
-- the Weapon workshop. Its page in the Studio writes this file. You can change
-- it by hand too, as long as it stays plain values: no sums and no functions.
]]

-- The kit's lists, which are written as lists even when they are empty.
local LISTS = { slots = true, weapons = true, parts = true, finishes = true, builds = true }

-- The order a kit's names are written in; the rest follow by letter.
local ORDER = {}
for place, name in
	{
		"format", "id", "number", "name", "class", "about", "health", "tags", "slot", "slots", "fits", "needs", "blocks",
		"adds", "weapon", "parts", "starts", "finish", "stats", "changes", "colours", "main", "second", "glow", "material",
		"for_looks", "unlock", "level", "price", "find", "mounts", "point", "at", "turn", "size", "look", "object", "eye", "flash", "picture",
		"wide", "tall", "mid", "views", "dots", "paint", "overlay", "shape", "kind", "style", "seed", "length", "bulk", "barrel", "rake", "wear", "wood", "weapons", "finishes", "builds", "ratings", "used",
	}
do
	ORDER[name] = place
end

--- Whether the name `a` is written before `b`.
function kit_file.before(a: string, b: string): boolean
	local x, y = ORDER[a] or 1000, ORDER[b] or 1000
	if x ~= y then
		return x < y
	end
	return a < b
end

local KEYWORDS = {}
for _, word in
	{
		"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or",
		"repeat", "return", "then", "true", "until", "while",
	}
do
	KEYWORDS[word] = true
end

local function quote(text: string): string
	return '"' .. string.gsub(text, '[%z\1-\31"\\]', function(letter)
		if letter == '"' or letter == "\\" then
			return "\\" .. letter
		elseif letter == "\n" then
			return "\\n"
		elseif letter == "\t" then
			return "\\t"
		end
		return string.format("\\%03d", string.byte(letter))
	end) .. '"'
end

local function plain(value: any): string
	if type(value) == "string" then
		return quote(value)
	elseif type(value) == "number" and value ~= math.floor(value) then
		return string.format("%.10g", value)
	elseif type(value) == "number" then
		return string.format("%d", value)
	end
	return tostring(value)
end

-- `value` in Luau: on one line where it fits, else a line for each thing.
local function write(value: any, deep: string): string
	if type(value) ~= "table" then
		return plain(value)
	end
	local names, out = {}, {}
	if value[1] ~= nil then
		for _, item in value do
			table.insert(out, write(item, deep .. "\t"))
		end
	else
		for name in value do
			table.insert(names, name)
		end
		table.sort(names, kit_file.before)
		for _, name in names do
			local key = if string.match(name, "^[%a_][%w_]*$") and not KEYWORDS[name] then name else `[{quote(name)}]`
			table.insert(out, key .. " = " .. write(value[name], deep .. "\t"))
		end
	end
	if #out == 0 then
		return "{}"
	end
	local line = "{ " .. table.concat(out, ", ") .. " }"
	if deep ~= "" and #line + #deep * 4 <= 116 and not string.find(line, "\n", 1, true) then
		return line
	end
	local inner = "\n" .. deep .. "\t"
	return "{" .. inner .. table.concat(out, "," .. inner) .. ",\n" .. deep .. "}"
end

--- The module's source for `kit`.
function kit_file.write(kit): string
	return HEAD .. "return " .. write(kit, "") .. "\n"
end

--- `kit` as JSON, for another game or another engine: a line for each weapon,
--- slot, part, finish and build, so two of them compare well.
function kit_file.to_json(kit): string
	local function line(value): string
		return (string.gsub(json.encode(value, kit_file.before), "\n%s*", " "))
	end
	local names, out = {}, {}
	for name in kit do
		table.insert(names, name)
	end
	table.sort(names, kit_file.before)
	for _, name in names do
		local value = kit[name]
		if LISTS[name] then
			local entries = {}
			for _, entry in value do
				table.insert(entries, "    " .. line(entry))
			end
			table.insert(out, `  "{name}": ` .. if #entries > 0 then `[\n{table.concat(entries, ",\n")}\n  ]` else "[]")
		else
			table.insert(out, `  "{name}": ` .. line(value))
		end
	end
	return "{\n" .. table.concat(out, ",\n") .. "\n}\n"
end

--------------------------------------------------------------------------------
-- Reading it back
--------------------------------------------------------------------------------

local ESCAPES = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v" }

--- The kit a module's `source` gives, or nil and what to change in it.
function kit_file.read(source: string): (any, string?)
	local at = 1

	local function stop(why: string)
		local _, line = string.gsub(string.sub(source, 1, at), "\n", "")
		error(`Line {line + 1} of modules/{kit_file.ID}.luau {why}`, 0)
	end

	local function skip()
		while true do
			local _, last = string.find(source, "^%s+", at)
			if last then
				at = last + 1
			end
			if string.sub(source, at, at + 1) ~= "--" then
				return
			end
			local _, open, level = string.find(source, "^%-%-%[(=*)%[", at)
			if open then
				local _, close = string.find(source, "]" .. level .. "]", open + 1, true)
				if not close then
					stop("opens a comment that never ends.")
				end
				at = close + 1
			else
				at = (string.find(source, "\n", at, true) or #source) + 1
			end
		end
	end

	local function text_from(mark: string): string
		local out = {}
		at += 1
		while true do
			local letter = string.sub(source, at, at)
			if letter == "" or letter == "\n" then
				stop("has words with no closing quote.")
			elseif letter == mark then
				at += 1
				return table.concat(out)
			elseif letter == "\\" then
				local after = string.sub(source, at + 1, at + 1)
				local digits = string.match(source, "^%d%d?%d?", at + 1)
				local wide = string.match(source, "^u{(%x+)}", at + 1)
				local hex = string.match(source, "^x(%x%x)", at + 1)
				if digits then
					table.insert(out, string.char(math.min(tonumber(digits) :: number, 255)))
					at += 1 + #digits
				elseif wide then
					table.insert(out, utf8.char(tonumber(wide, 16) :: number))
					at += 4 + #wide
				elseif hex then
					table.insert(out, string.char(tonumber(hex, 16) :: number))
					at += 4
				else
					table.insert(out, ESCAPES[after] or after)
					at += 2
				end
			else
				local run = string.match(source, "^[^\\\n\"']+", at) or letter
				table.insert(out, run)
				at += #run
			end
		end
	end

	local value

	local function list()
		local out, place = {}, 0
		at += 1
		while true do
			skip()
			local letter = string.sub(source, at, at)
			if letter == "}" then
				at += 1
				return out
			elseif letter == "" then
				stop("ends before its last } closes.")
			end
			local name = string.match(source, "^([%a_][%w_]*)%s*=", at)
			if name and not KEYWORDS[name] then
				at = (string.find(source, "=", at, true) :: number) + 1
				out[name] = value()
			elseif letter == "[" and not string.find(source, "^%[=*%[", at) then
				at += 1
				local key = value()
				skip()
				if string.sub(source, at, at) ~= "]" then
					stop("has a [ with no ].")
				end
				at += 1
				skip()
				if string.sub(source, at, at) ~= "=" then
					stop("has a name in [ ] with no = after it.")
				end
				at += 1
				if key == nil then
					stop("has nothing between [ and ].")
				end
				out[key] = value()
			else
				place += 1
				out[place] = value()
			end
			skip()
			local mark = string.sub(source, at, at)
			if mark == "," or mark == ";" then
				at += 1
			elseif mark ~= "}" then
				stop("has something the workshop can't read as a plain value. Keep sums, functions and other scripts out of the kit.")
			end
		end
	end

	function value()
		skip()
		local letter = string.sub(source, at, at)
		if letter == "{" then
			return list()
		elseif letter == '"' or letter == "'" then
			return text_from(letter)
		end
		local _, open, level = string.find(source, "^%[(=*)%[", at)
		if open then
			local close, last = string.find(source, "]" .. level .. "]", open + 1, true)
			if not close then
				stop("has long words that never end.")
			end
			local words = string.sub(source, open + 1, close - 1)
			at = last + 1
			return (string.gsub(words, "^\r?\n", ""))
		end
		local number = string.match(source, "^%-?%s*%d[%w_%.]*[%+%-]?%d*", at) or string.match(source, "^%-?%s*%.%d+", at)
		if number then
			local short = string.match(number, "^(.-[^eE])[%+%-]%d*$")
			if short and not string.match(number, "[eE][%+%-]%d+$") then
				number = short
			end
			local read = tonumber((string.gsub(number, "[%s_]", "")))
			if not read then
				stop(`has {number}, which is no number.`)
			end
			at += #number
			return read
		end
		local word = string.match(source, "^[%a_][%w_]*", at)
		if word == "true" or word == "false" or word == "nil" then
			at += #word
			if word == "nil" then
				return nil
			end
			return word == "true"
		end
		stop(`has {if word then "`" .. word .. "`" else "something"} where a plain value goes. Keep sums, functions and other scripts out of the kit.`)
		return nil
	end

	local ok, answer = pcall(function()
		skip()
		if string.match(source, "^return[%s{]", at) == nil then
			stop("has something before `return`. The kit is one table of plain values.")
		end
		at += 6
		local kit = value()
		skip()
		if string.sub(source, at, at) == ";" then
			at += 1
			skip()
		end
		if at <= #source then
			stop("has something after the kit's last }.")
		end
		if type(kit) ~= "table" then
			error(`modules/{kit_file.ID}.luau gives no table. The kit is one table of plain values.`, 0)
		end
		return kit
	end)
	if ok then
		return answer, nil
	end
	return nil, tostring(answer)
end

-- `value` without JSON's nulls, which a kit has no use for.
local function without_null(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	if value[1] ~= nil then
		for _, item in value do
			if item ~= json.null then
				table.insert(out, without_null(item))
			end
		end
		return out
	end
	for name, item in value do
		if item ~= json.null then
			out[name] = without_null(item)
		end
	end
	return out
end

--- The kit that `text` gives: JSON as `to_json` writes it, with or without a
--- fence round it, or a kit module's own source. Nil and why when it isn't
--- one. What is in it still has to go through the rules' `check`.
function kit_file.from_text(text: string): (any, string?)
	local fenced = string.match(text, "```%w*%s*\n(.*)\n%s*```")
	text = fenced or text
	local kit
	if string.match(text, "^%s*[{%[]") then
		local ok, value = pcall(json.decode, text)
		if not ok then
			return nil, `it is {(string.gsub(tostring(value), "^.-:%d+: ", ""))}.`
		end
		kit = without_null(value)
	elseif not string.find(text, "return%s*{") then
		return nil, "it is neither JSON nor a kit module's own text."
	else
		local why
		kit, why = kit_file.read(text)
		if not kit then
			return nil, why
		end
	end
	if type(kit) ~= "table" or type(kit.weapons) ~= "table" and type(kit.parts) ~= "table" and type(kit.finishes) ~= "table" then
		return nil, "it has no list of weapons, parts or finishes."
	end
	-- Words somebody wrote by hand may leave out what never varies.
	kit.format = kit.format or 1
	return kit, nil
end

return kit_file
