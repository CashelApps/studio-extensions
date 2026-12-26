-- Reads a table written in Luau, such as the game's `rpg_book`, without
-- running it, and remembers where in the text each part of it stands. So
-- the tools change the entries they were asked to and leave the rest of
-- the file, its comments and its order as the person has them.
--
-- A read value is a node: `{ at, stop, value }` for words, numbers, true
-- and false; `{ at, stop, list, keys, order }` for a table, with a node for
-- each of its parts; and `{ at, stop, module }` for a part that lives in a
-- module of its own, `require(game.ReplicatedStorage.rpg_book_items)`.
local Literal = {}

local function line_of(text, at)
	local _, breaks = string.gsub(string.sub(text, 1, at - 1), "\n", "")
	return breaks + 1
end

local function fail(text, at, what)
	error(`line {line_of(text, at)}: {what}`, 0)
end

-- The next place in `text` from `at` that is neither space nor a comment.
local function skip(text, at)
	while true do
		at = string.find(text, "%S", at) or #text + 1
		if string.sub(text, at, at + 1) ~= "--" then
			return at
		end
		local open, first = string.find(text, "^%-%-%[=*%[", at)
		if open then
			local marks = string.rep("=", first - at - 3)
			local _, last = string.find(text, `]{marks}]`, first, true)
			at = (last or #text) + 1
		else
			at = (string.find(text, "\n", at, true) or #text) + 1
		end
	end
end
Literal.skip = skip

local ESCAPES = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v" }

local function read_words(text, at)
	local quote = string.sub(text, at, at)
	local parts, i = {}, at + 1
	while true do
		local stop = string.find(text, `[\\\n{quote}]`, i)
		if not stop or string.sub(text, stop, stop) == "\n" then
			fail(text, at, "words with no closing quote")
		end
		table.insert(parts, string.sub(text, i, stop - 1))
		if string.sub(text, stop, stop) == quote then
			return table.concat(parts), stop
		end
		local after = string.sub(text, stop + 1, stop + 1)
		local digits = string.match(text, "^%d%d?%d?", stop + 1)
		local wide = string.match(text, "^u{(%x+)}", stop + 1)
		if wide then
			table.insert(parts, utf8.char(tonumber(wide, 16)))
			i = stop + 4 + #wide
		elseif after == "x" then
			table.insert(parts, string.char(tonumber(string.sub(text, stop + 2, stop + 3), 16) or 63))
			i = stop + 4
		elseif digits then
			table.insert(parts, string.char(math.min(255, tonumber(digits))))
			i = stop + 1 + #digits
		else
			table.insert(parts, ESCAPES[after] or after)
			i = stop + 2
		end
	end
end

local read

local function read_table(text, at, depth)
	local node = { at = at, list = {}, keys = {}, order = {} }
	local i = skip(text, at + 1)
	while string.sub(text, i, i) ~= "}" do
		if i > #text then
			fail(text, at, "a { that is never closed")
		end
		local from = i
		local key = nil
		local name, after = string.match(text, "^([%a_][%w_]*)%s*()=", i)
		if name then
			key, i = name, skip(text, after + 1)
		elseif string.sub(text, i, i) == "[" and not string.match(text, "^%[=*%[", i) then
			local inside
			inside, i = read(text, skip(text, i + 1), depth + 1)
			if type(inside.value) ~= "string" and type(inside.value) ~= "number" then
				fail(text, from, "a key that is neither a name nor a number")
			end
			key = inside.value
			i = skip(text, i)
			if string.sub(text, i, i) ~= "]" then
				fail(text, i, "a key's ] is missing")
			end
			i = skip(text, i + 1)
			if string.sub(text, i, i) ~= "=" then
				fail(text, i, "a = is missing after a key")
			end
			i = skip(text, i + 1)
		end
		local part
		part, i = read(text, i, depth + 1)
		part.from = from
		if key == nil then
			table.insert(node.list, part)
		else
			if node.keys[key] == nil then
				table.insert(node.order, key)
			end
			node.keys[key] = part
		end
		i = skip(text, i)
		local mark = string.sub(text, i, i)
		if mark == "," or mark == ";" then
			part.comma = i
			i = skip(text, i + 1)
		elseif mark ~= "}" then
			fail(text, i, `a comma is missing before {string.format("%q", string.sub(text, i, i + 11))}`)
		end
	end
	node.stop = i
	return node, i + 1
end

-- Reads the value that starts at `at`: its node, and the place after it.
function read(text, at, depth)
	if depth > 40 then
		fail(text, at, "tables too deep in one another")
	end
	local c = string.sub(text, at, at)
	if c == "{" then
		return read_table(text, at, depth)
	elseif c == '"' or c == "'" then
		local words, stop = read_words(text, at)
		return { at = at, stop = stop, value = words }, stop + 1
	end
	local open, first = string.find(text, "^%[=*%[", at)
	if open then
		local marks = string.rep("=", first - at - 1)
		local close, last = string.find(text, `]{marks}]`, first + 1, true)
		if not close then
			fail(text, at, "long words that are never closed")
		end
		return { at = at, stop = last, value = (string.gsub(string.sub(text, first + 1, close - 1), "^\n", "")) }, last + 1
	end
	local number = string.match(text, "^%-?%s*0[xX]%x+", at) or string.match(text, "^%-?%s*[%d%.][%d_]*%.?%d*[eE]?[%+%-]?%d*", at)
	if number then
		-- `3 -2` reads as a sum the pattern takes too much of.
		local value = tonumber((string.gsub(number, "[%s_]", "")))
		while not value and #number > 1 do
			number = string.sub(number, 1, -2)
			value = tonumber((string.gsub(number, "[%s_]", "")))
		end
		if value then
			return { at = at, stop = at + #number - 1, value = value }, at + #number
		end
	end
	local word = string.match(text, "^[%a_][%w_]*", at)
	if word == "true" or word == "false" or word == "nil" then
		local value = nil
		if word ~= "nil" then
			value = word == "true"
		end
		return { at = at, stop = at + #word - 1, value = value }, at + #word
	elseif word == "require" then
		local whole, name = string.match(text, "^(require%s*%(%s*game%.ReplicatedStorage%.([%w_]+)%s*%))", at)
		if not whole then
			whole, name = string.match(text, '^(require%s*%(%s*game%.ReplicatedStorage%[%s*"([%w_%-]+)"%s*%]%s*%))', at)
		end
		if whole then
			return { at = at, stop = at + #whole - 1, module = name }, at + #whole
		end
	end
	fail(text, at, `it can't read {string.format("%q", string.sub(text, at, at + 23))}; the book holds only words, numbers, true, false and tables of them`)
end

-- Reads a module that returns one written table. Stops with where and what
-- in plain words when it can't.
function Literal.read(text)
	local at = skip(text, 1)
	local _, after = string.find(text, "^return%f[^%w_]", at)
	if not after then
		fail(text, at, "it doesn't start by returning a table")
	end
	at = skip(text, after + 1)
	local node, stop = read(text, at, 0)
	if skip(text, stop) <= #text then
		fail(text, skip(text, stop), "there is more after the table it returns")
	end
	return node
end

-- A node's value as a plain table, its modules read with `module(name)`.
function Literal.plain(node, module)
	if node.module then
		local inner = module(node.module)
		return if inner then Literal.plain(inner, module) else nil
	end
	if not node.list then
		return node.value
	end
	local out = {}
	for i, part in ipairs(node.list) do
		out[i] = Literal.plain(part, module)
	end
	for _, key in ipairs(node.order) do
		out[key] = Literal.plain(node.keys[key], module)
	end
	return out
end

-- Words as Luau writes them.
function Literal.words(value)
	local out = string.gsub(value, '[%c"\\]', function(c)
		if c == "\n" then
			return "\\n"
		elseif c == '"' or c == "\\" then
			return "\\" .. c
		end
		return string.format("\\%03d", string.byte(c))
	end)
	return `"{out}"`
end

-- A number as a person writes it: no needless decimals.
function Literal.number(value)
	if value % 1 == 0 and math.abs(value) < 1e15 then
		return string.format("%d", value)
	end
	for places = 1, 12 do
		local text = string.format(`%.{places}f`, value)
		if tonumber(text) == value then
			return text
		end
	end
	return string.format("%.17g", value)
end

local NAME = "^[%a_][%w_]*$"
local RESERVED = {}
for _, word in ipairs({ "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while" }) do
	RESERVED[word] = true
end

function Literal.key(name)
	if type(name) == "string" then
		return if string.match(name, NAME) and not RESERVED[name] then name else `[{Literal.words(name)}]`
	end
	return `[{Literal.number(name)}]`
end

-- Any plain value on one line, its named parts in the order of their names.
function Literal.line(value)
	if type(value) == "string" then
		return Literal.words(value)
	elseif type(value) == "number" then
		return Literal.number(value)
	elseif type(value) ~= "table" then
		return tostring(value)
	end
	local parts, names = {}, {}
	for _, part in ipairs(value) do
		table.insert(parts, Literal.line(part))
	end
	for name in value do
		if not (type(name) == "number" and name % 1 == 0 and name >= 1 and name <= #value) then
			table.insert(names, name)
		end
	end
	table.sort(names, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, name in ipairs(names) do
		table.insert(parts, `{Literal.key(name)} = {Literal.line(value[name])}`)
	end
	return if #parts == 0 then "{}" else `\{ {table.concat(parts, ", ")} }`
end

return Literal
