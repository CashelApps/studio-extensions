-- The encounter book in a game: read from the module it is kept in, changed
-- and written back. It is a plain table with no code in it, so any engine or
-- tool can read it, and a person can too.
local Rules = require("../game/rules")
local Json = require("./json")

local Book = {}
Book.MODULE = "encounters"
Book.PATH = "modules/encounters.luau"

local HEADER = [[
-- The game's encounter book: its fighters, their attacks and phases, and its
-- fights. The Boss Fights window writes this file. You can edit it here too:
-- keep it a plain table, with no code in it.
return ]]

-- The order words are written in: as the rules list them, so a book reads
-- the same way every time.
local ORDER = {}
do
	local n = 0
	local function add(key)
		if not ORDER[key] then
			n = n + 1
			ORDER[key] = n
		end
	end
	add("book")
	for _, fields in ipairs({ Rules.FIGHTER, Rules.FIGHT, Rules.ATTACK, Rules.PHASE }) do
		for _, field in ipairs(fields) do
			add(field.key)
		end
	end
	for _, key in ipairs({ "phases", "attacks", "waves", "fighters", "fights" }) do
		add(key)
	end
	-- An attack or a phase leads with what it is called, a wave with who comes.
	ORDER.id = 0
	ORDER.fighter = 0.2
	ORDER.name = 0.5
end
Book.ORDER = ORDER

local WORDS = {
	["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true, ["elseif"] = true, ["end"] = true,
	["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true, ["in"] = true, ["local"] = true,
	["nil"] = true, ["not"] = true, ["or"] = true, ["repeat"] = true, ["return"] = true, ["then"] = true,
	["true"] = true, ["until"] = true, ["while"] = true, ["continue"] = true,
}

local function quoted(s)
	s = string.gsub(s, '[%c"\\]', function(c)
		if c == "\n" then
			return "\\n"
		elseif c == '"' or c == "\\" then
			return "\\" .. c
		end
		return string.format("\\%03d", string.byte(c))
	end)
	return '"' .. s .. '"'
end

local function keys_of(v)
	local keys = {}
	for key in pairs(v) do
		if type(key) == "string" then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys, function(a, b)
		local pa, pb = ORDER[a] or 1000, ORDER[b] or 1000
		if pa ~= pb then
			return pa < pb
		end
		return a < b
	end)
	return keys
end

local function literal(v, indent)
	if type(v) == "string" then
		return quoted(v)
	elseif type(v) == "number" then
		return Json.number(v)
	elseif type(v) == "boolean" then
		return v and "true" or "false"
	elseif type(v) ~= "table" then
		return "nil"
	end
	local parts = {}
	local nested = false
	for _, one in ipairs(v) do
		nested = nested or type(one) == "table"
		parts[#parts + 1] = literal(one, indent .. "\t")
	end
	for _, key in ipairs(keys_of(v)) do
		local name = string.find(key, "^[%a_][%w_]*$") and not WORDS[key] and key or "[" .. quoted(key) .. "]"
		nested = nested or type(v[key]) == "table" and next(v[key]) ~= nil
		parts[#parts + 1] = name .. " = " .. literal(v[key], indent .. "\t")
	end
	if #parts == 0 then
		return "{}"
	end
	local line = table.concat(parts, ", ")
	if not nested and #line < 90 then
		return "{ " .. line .. " }"
	end
	-- Plain values share a line while they fit; each part of its own starts
	-- one.
	local lines, now = {}, ""
	for _, part in ipairs(parts) do
		if string.find(part, "\n", 1, true) or string.find(part, "= {", 1, true) or string.find(part, "^{") then
			if now ~= "" then
				lines[#lines + 1] = now
				now = ""
			end
			lines[#lines + 1] = part .. ","
		elseif #now + #part > 96 then
			lines[#lines + 1] = now
			now = part .. ","
		else
			now = now == "" and part .. "," or now .. " " .. part .. ","
		end
	end
	if now ~= "" then
		lines[#lines + 1] = now
	end
	local deeper = indent .. "\t"
	return "{\n" .. deeper .. table.concat(lines, "\n" .. deeper) .. "\n" .. indent .. "}"
end

-- The module's text for a book as written.
function Book.text(raw)
	return HEADER .. literal(raw, "") .. "\n"
end

-- The table a module's text returns, or nil and what is wrong. It reads
-- plain tables only: words, numbers, true and false, and comments.
function Book.parse(source)
	local at = 1
	local value
	local function wrong(what)
		local line = 1
		for _ in string.gmatch(string.sub(source, 1, at - 1), "\n") do
			line = line + 1
		end
		error({ book = "line " .. line .. ": " .. what }, 0)
	end
	local function space()
		while true do
			at = string.find(source, "[^ \t\r\n]", at) or #source + 1
			if string.sub(source, at, at + 1) ~= "--" then
				return
			end
			local eq = string.match(source, "^%-%-%[(=*)%[", at)
			if eq then
				local _, stop = string.find(source, "]" .. eq .. "]", at, true)
				at = (stop or #source) + 1
			else
				at = string.find(source, "\n", at, true) or #source + 1
			end
		end
	end
	local function words()
		local long = string.match(source, "^%[(=*)%[", at)
		if long then
			local open = at + #long + 2
			local stop, last = string.find(source, "]" .. long .. "]", open, true)
			if not stop then
				wrong("words that never end")
			end
			at = last + 1
			return (string.gsub(string.sub(source, open, stop - 1), "^\r?\n", ""))
		end
		local mark = string.sub(source, at, at)
		at = at + 1
		local parts = {}
		while true do
			local c = string.sub(source, at, at)
			if c == "" or c == "\n" then
				wrong("words that never end")
			elseif c == mark then
				at = at + 1
				return table.concat(parts)
			elseif c == "\\" then
				local digits = string.match(source, "^%d%d?%d?", at + 1)
				local letter = string.sub(source, at + 1, at + 1)
				if digits then
					parts[#parts + 1] = string.char(tonumber(digits) % 256)
					at = at + 1 + #digits
				else
					local named = { n = "\n", t = "\t", r = "\r" }
					parts[#parts + 1] = named[letter] or letter
					at = at + 2
				end
			else
				local stop = string.find(source, "[\\\n" .. mark .. "]", at) or #source + 1
				parts[#parts + 1] = string.sub(source, at, stop - 1)
				at = stop
			end
		end
	end
	local function starts_words()
		local c = string.sub(source, at, at)
		return c == '"' or c == "'" or string.find(source, "^%[=*%[", at) ~= nil
	end
	value = function(depth)
		if depth > 30 then
			wrong("too many tables inside each other")
		end
		space()
		if starts_words() then
			return words()
		end
		if string.sub(source, at, at) == "{" then
			local out, n = {}, 0
			at = at + 1
			while true do
				space()
				local c = string.sub(source, at, at)
				if c == "}" then
					at = at + 1
					return out
				elseif c == "" then
					wrong("a table that never ends")
				end
				local key
				local name = string.match(source, "^([%a_][%w_]*)%s*=[^=]", at)
				if name then
					key = name
					at = string.find(source, "=", at, true) + 1
				elseif c == "[" and not string.find(source, "^%[=*%[", at) then
					at = at + 1
					key = value(depth + 1)
					space()
					if string.sub(source, at, at) ~= "]" then
						wrong("a ] is missing")
					end
					at = at + 1
					space()
					if string.sub(source, at, at) ~= "=" then
						wrong("an = is missing")
					end
					at = at + 1
				end
				local one = value(depth + 1)
				if key ~= nil then
					out[key] = one
				else
					n = n + 1
					out[n] = one
				end
				space()
				local after = string.sub(source, at, at)
				if after == "," or after == ";" then
					at = at + 1
				elseif after ~= "}" then
					wrong("a comma is missing")
				end
			end
		end
		local word = string.match(source, "^[%a_][%w_]*", at)
		if word == "true" or word == "false" then
			at = at + #word
			return word == "true"
		elseif word then
			wrong("`" .. word .. "` is code, and a book is a plain table")
		end
		local number = string.match(source, "^%-?%s*%d+%.?%d*[eE][+-]?%d+", at)
			or string.match(source, "^%-?%s*%.%d+[eE][+-]?%d+", at)
			or string.match(source, "^%-?%s*%d+%.?%d*", at)
			or string.match(source, "^%-?%s*%.%d+", at)
		local n = number and tonumber((string.gsub(number, "%s", "")))
		if not n then
			wrong("something a plain table can't hold")
		end
		at = at + #number
		return n
	end
	local ok, answer = pcall(function()
		space()
		if not string.find(source, "^return[%s{]", at) then
			wrong("it should start with `return {`")
		end
		at = at + 6
		local out = value(1)
		space()
		if at <= #source then
			wrong("there is more after the table")
		end
		return out
	end)
	if ok then
		return answer
	end
	return nil, type(answer) == "table" and answer.book or tostring(answer)
end

function Book.new()
	return { book = Rules.BOOK, fighters = {}, fights = {} }
end

-- A copy to change, so what was read stays as it was.
function Book.copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for key, one in pairs(v) do
		out[key] = Book.copy(one)
	end
	return out
end

-- Everybody who comes into play as a copy, by id, each with the fight it is
-- for ("" for none): who the waves of the book's fights bring in, and whoever
-- those call to help, or one of `standing`, the fighters the scene holds as
-- { fighter, fight }.
function Book.copied(book, standing)
	local out = {}
	local function calls(sheet, fight)
		for _, phase in ipairs(sheet and sheet.phases or {}) do
			for id in pairs(Book.who(book, {}, { phase.call })) do
				out[id] = out[id] or fight
			end
		end
	end
	for _, fight in ipairs(book.fight_ids) do
		for id in pairs(Book.who(book, book.fights[fight].waves)) do
			out[id] = out[id] or fight
		end
	end
	for _, one in ipairs(standing) do
		calls(book.fighters[one.fighter], one.fight)
	end
	return out
end

-- Everybody the waves of `cast` bring in, and whoever those call to help, by
-- id. More fighters can be given in `more`.
function Book.who(book, cast, more)
	local who = {}
	local function add(id)
		local sheet = book.fighters[id]
		if sheet and not who[id] then
			who[id] = sheet
			for _, phase in ipairs(sheet.phases) do
				add(phase.call)
			end
		end
	end
	for _, wave in ipairs(cast) do
		for _, call in ipairs(wave) do
			add(call.fighter)
		end
	end
	for _, id in ipairs(more or {}) do
		add(id)
	end
	return who
end

function Book.json(raw)
	return Json.write(raw, ORDER)
end

return Book
