-- Changes the game's `rpg_book` where it was asked to, and leaves every
-- other line of it as the person has it: their comments, their order and
-- their own way of laying it out.
--
-- A book is one module, `rpg_book`. When it grows past what one module
-- holds, its longest section moves to a module of its own, such as
-- `rpg_book_items`, and the book names it in its place.
local Literal = require("./literal")
local Rules = require("game/rules")

local Writing = {}

Writing.MAIN = "rpg_book"
-- A module holds 64 KiB; a section moves out before the book is there.
local MOST_TEXT = 60000
-- An entry longer than this is written with a line for each field.
local ONE_LINE = 220

-- Each section by its name, its fields in the order they are written.
-- `skills` are read and written as a section of their own, though they
-- stand in their trees.
local SECTIONS = {}
for _, section in ipairs(Rules.SECTIONS) do
	SECTIONS[section.name] = section
	for _, field in ipairs(section.fields) do
		if field[2] == "list" then
			SECTIONS[field[1]] = { name = field[1], one = field.one, fields = field.fields, inside = section.name }
		end
	end
end
SECTIONS.levels = { name = "levels", one = "levels", fields = Rules.LEVELS }
Writing.SECTIONS = SECTIONS

local function field_of(section, name)
	for at, field in ipairs(SECTIONS[section].fields) do
		if field[1] == name then
			return field, at
		end
	end
	return nil
end

--------------------------------------------------------------- writing out

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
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

local text_of

-- One row of a `gives` or `drops` list, its fields in their order.
local function row_text(fields, row)
	local parts, known = {}, {}
	for _, field in ipairs(fields) do
		known[field[1]] = true
		local value = row[field[1]]
		if value ~= nil and not same(value, field[3]) then
			table.insert(parts, `{field[1]} = {text_of(field, value)}`)
		end
	end
	local rest = {}
	for name, value in row do
		if not known[name] then
			rest[name] = value
		end
	end
	if next(rest) ~= nil then
		table.insert(parts, (string.gsub(Literal.line(rest), "^{ (.*) }$", "%1")))
	end
	return `\{ {table.concat(parts, ", ")} }`
end

-- A field's value as the book writes it.
function text_of(field, value)
	local kind = field[2]
	if (kind == "gives" or kind == "drops") and type(value) == "table" then
		local rows = {}
		for _, row in ipairs(value) do
			table.insert(rows, if type(row) == "table" then row_text(Rules.rows_of(kind), row) else Literal.line(row))
		end
		return if #rows == 0 then "{}" else `\{ {table.concat(rows, ", ")} }`
	end
	return Literal.line(value)
end

-- Whether a value says no more than leaving its field out does.
local function says_nothing(field, value)
	return same(value, field[3]) or (type(value) == "table" and next(value) == nil)
end

local entry_text

local function list_text(section, list, indent)
	local lines = {}
	for _, entry in ipairs(list) do
		table.insert(lines, `{indent}\t{entry_text(section, entry, indent .. "\t")},`)
	end
	return if #lines == 0 then "{}" else `\{\n{table.concat(lines, "\n")}\n{indent}}`
end

-- A whole entry, on one line when it is short.
function entry_text(section, entry, indent)
	local parts, tall = {}, false
	for _, field in ipairs(SECTIONS[section].fields) do
		local value = entry[field[1]]
		if value ~= nil and not says_nothing(field, value) then
			if field[2] == "list" then
				tall = true
				table.insert(parts, `{field[1]} = {list_text(field[1], value, indent .. "\t")}`)
			else
				table.insert(parts, `{field[1]} = {text_of(field, value)}`)
			end
		end
	end
	local line = table.concat(parts, ", ")
	if tall or #line > ONE_LINE then
		return `\{\n{indent}\t{table.concat(parts, `,\n{indent}\t`)},\n{indent}}`
	end
	return `\{ {line} }`
end

---------------------------------------------------------------- the book

local Book = {}
Book.__index = Book

-- Opens a book. `source(name)` answers a module's text, or nil when the
-- game has no module of that name.
function Writing.open(source)
	local book = setmetatable({ source = source, texts = {}, roots = {}, changed = {} }, Book)
	if not book:text(Writing.MAIN) then
		return nil
	end
	return book
end

function Book:text(name)
	if self.texts[name] == nil then
		self.texts[name] = self.source(name) or false
	end
	return self.texts[name] or nil
end

-- A module's text as nodes. Stops, naming the module and its line, when it
-- isn't a plain written table.
function Book:root(name)
	if not self.roots[name] then
		local text = self:text(name)
		if not text then
			error(`The book names a module, {name}, that the game doesn't have.`, 0)
		end
		local ok, node = pcall(Literal.read, text)
		if not ok then
			error(`modules/{name}.luau, {node}. Nothing changed.`, 0)
		end
		self.roots[name] = node
	end
	return self.roots[name]
end

-- The whole book as a plain table, for `Rules.read`.
function Book:given()
	return Literal.plain(self:root(Writing.MAIN), function(name)
		return self:root(name)
	end)
end

-- Puts `new` in place of a module's text from `from` to `to`.
function Book:splice(name, from, to, new)
	local text = self:text(name)
	self.texts[name] = string.sub(text, 1, from - 1) .. new .. string.sub(text, to + 1)
	self.roots[name] = nil
	self.changed[name] = true
end

-- The module a section stands in and its node, or nil when the book has
-- no such section yet.
function Book:section(name)
	local module, node = Writing.MAIN, self:root(Writing.MAIN).keys[name]
	local deep = 0
	while node and node.module do
		deep += 1
		module, node = node.module, self:root(node.module)
		if deep > 8 then
			error(`The book's {name} name one module after another without end.`, 0)
		end
	end
	if node and not node.list then
		error(`The book's {name} aren't a table. Nothing changed.`, 0)
	end
	return module, node
end

-- The spaces a place's line starts with, and whether the place is the
-- first thing on it.
local function line_start(text, at)
	local start = at
	while start > 1 and string.sub(text, start - 1, start - 1) ~= "\n" do
		start -= 1
	end
	local indent = string.match(text, "^[ \t]*", start)
	return indent, start + #indent == at, start
end

-- Adds one part after a table's last, or before `before`, laid out as the
-- table is: on lines of their own, or on the same line.
function Book:insert(name, node, part, before)
	local text = self:text(name)
	local last = nil
	local function later(one)
		if not last or one.at > last.at then
			last = one
		end
	end
	for _, one in ipairs(node.list) do
		later(one)
	end
	for _, one in node.keys do
		later(one)
	end
	if before then
		local indent, first = line_start(text, before.from)
		self:splice(name, before.from, before.from - 1, if first then `{part},\n{indent}` else `{part}, `)
	elseif not last then
		local indent = line_start(text, node.at)
		self:splice(name, node.at, node.stop, `\{\n{indent}\t{part},\n{indent}}`)
	else
		local indent, first = line_start(text, last.from)
		local after = last.comma or last.stop
		local comma = if last.comma then "" else ","
		if first then
			-- A comment that ends the last part's line stays on it.
			local rest = string.match(text, "^[ \t]*%-%-[^\n]*", after + 1)
			if rest and not string.match(rest, "^[ \t]*%-%-%[=*%[") then
				self:splice(name, after + 1, after + #rest, `{comma}{rest}\n{indent}{part},`)
			else
				self:splice(name, after + 1, after, `{comma}\n{indent}{part},`)
			end
		else
			self:splice(name, after + 1, after, `{comma} {part}`)
		end
	end
end

-- Takes one part out of a table, and its line when it has one to itself.
function Book:cut(name, part)
	local text = self:text(name)
	local from, to = part.from, part.comma or part.stop
	local _, first, start = line_start(text, from)
	local rest = string.match(text, "^[ \t]*\n", to + 1)
	if first and rest then
		self:splice(name, start, to + #rest, "")
	else
		local spaces = string.match(text, "^[ \t]*", to + 1)
		self:splice(name, from, to + #spaces, "")
	end
end

-- Where an entry stands: its module, its node, and the list it is in.
-- A skill is found in whichever tree has it.
function Book:find(section, id)
	if SECTIONS[section].inside then
		local module, trees = self:section(SECTIONS[section].inside)
		for _, tree in ipairs(trees and trees.list or {}) do
			local list = tree.keys and tree.keys[section]
			for _, one in ipairs(list and list.list or {}) do
				if one.keys and one.keys.id and one.keys.id.value == id then
					return module, one, tree
				end
			end
		end
		return nil
	end
	local module, node = self:section(section)
	for _, one in ipairs(node and node.list or {}) do
		if one.keys and one.keys.id and one.keys.id.value == id then
			return module, one, node
		end
	end
	return nil
end

-- Sets one field of an entry, or takes it out when it says nothing.
function Book:set(section, id, name, value)
	local module, entry
	if section == "levels" then
		module, entry = self:section("levels")
	else
		module, entry = self:find(section, id)
	end
	local field, order = field_of(section, name)
	local part = entry.keys[name]
	if says_nothing(field, value) then
		if part then
			self:cut(module, part)
		end
		return
	end
	if part then
		local now = Literal.plain(part, function(inner)
			return self:root(inner)
		end)
		if not same(now, value) then
			self:splice(module, part.at, part.stop, text_of(field, value))
		end
		return
	end
	local before = nil
	for _, key in ipairs(entry.order) do
		local _, at = field_of(section, key)
		if at and at > order and (not before or entry.keys[key].from < before.from) then
			before = entry.keys[key]
		end
	end
	self:insert(module, entry, `{name} = {text_of(field, value)}`, before)
end

-- The next number for a new entry of a section: above every one it has
-- and every one it had, so nothing a player saved comes to mean something
-- else.
function Book:next_number(section)
	local field = field_of(section, "n")
	if not field then
		return nil
	end
	local given = self:given()
	local read = Rules.read(given)
	local taken, top = {}, 0
	for _, entry in ipairs(read[section]) do
		taken[entry.n] = true
		top = math.max(top, entry.n)
	end
	local last = type(given.last) == "table" and given.last[section]
	top = math.max(top, if type(last) == "number" then last else 0)
	if top < field[5] then
		return top + 1
	end
	for n = 1, field[5] do
		if not taken[n] then
			return n
		end
	end
	error(`The book holds {field[5]} {section} at most.`, 0)
end

-- Writes the number play gives every entry without one, so it keeps it
-- whatever is added before it.
function Book:number_all()
	local read = Rules.read(self:given())
	for _, section in ipairs({ "stats", "classes", "skills", "abilities", "rarities", "affixes" }) do
		for _, entry in ipairs(read[section]) do
			local _, node = self:find(section, entry.id)
			if node and not node.keys.n then
				self:set(section, entry.id, "n", entry.n)
			end
		end
	end
end

-- Writes an entry: a new one after the section's last, or the given fields
-- of the one the book has, the rest of it as it was. `section` is one of
-- the book's, `skills` (with the `tree` it stands on) or `levels`.
-- Answers whether the entry is new.
function Book:write(section, entry)
	local form = SECTIONS[section]
	if not form then
		error(`The book has no section called {tostring(section)}.`, 0)
	end
	for name in entry do
		if not field_of(section, name) and not (form.inside and name == "tree") then
			local names = {}
			for _, field in ipairs(form.fields) do
				table.insert(names, field[1])
			end
			local close = type(name) == "string" and Rules.near(name, names)
			error(
				`{if entry.id then `{form.one} {entry.id}` else section}: there is no field called {tostring(name)}{if close
					then `; did you mean {close}?`
					else `. It has {table.concat(names, ", ")}.`} Nothing changed.`,
				0
			)
		end
	end
	if section == "levels" then
		if not self:root(Writing.MAIN).keys.levels then
			local first = self:root(Writing.MAIN).order[1]
			local before = first and self:root(Writing.MAIN).keys[first]
			if first == "version" then
				before = self:root(Writing.MAIN).keys[self:root(Writing.MAIN).order[2]]
			end
			self:insert(Writing.MAIN, self:root(Writing.MAIN), "levels = {}", before)
		end
		for _, field in ipairs(form.fields) do
			if entry[field[1]] ~= nil then
				self:set("levels", nil, field[1], entry[field[1]])
			end
		end
		return false
	end
	if type(entry.id) ~= "string" or not string.match(entry.id, "^%l[%l%d_%-]*$") or #entry.id > 64 then
		error(`Every {form.one} needs an id of lower-case letters, digits and _, starting with a letter. Nothing changed.`, 0)
	end
	local _, node, home = self:find(section, entry.id)
	if node then
		local tree = form.inside and entry.tree
		if tree and home.keys.id.value ~= tree then
			-- It moves to another tree, whole.
			local module, trees = self:section(form.inside)
			local moved = string.sub(self:text(module), node.at, node.stop)
			local _, to = self:find(form.inside, tree)
			if not to then
				error(`The book has no {SECTIONS[form.inside].one} called {tree}. Nothing changed.`, 0)
			end
			self:cut(module, node)
			_, to = self:find(form.inside, tree)
			self:add(module, to, section, moved)
		end
		for _, field in ipairs(form.fields) do
			if field[1] ~= "id" and entry[field[1]] ~= nil then
				if field[2] == "list" then
					for _, one in ipairs(entry[field[1]]) do
						local inner = table.clone(one)
						inner.tree = entry.id
						self:write(field[1], inner)
					end
				else
					self:set(section, entry.id, field[1], entry[field[1]])
				end
			end
		end
		return false
	end
	local new = table.clone(entry)
	new.tree = nil
	if field_of(section, "n") and not new.n then
		new.n = self:next_number(section)
	end
	local lists = {}
	for _, field in ipairs(form.fields) do
		if field[2] == "list" and type(new[field[1]]) == "table" then
			lists[field[1]] = new[field[1]]
			new[field[1]] = nil
		end
	end
	if form.inside then
		if type(entry.tree) ~= "string" then
			error(`{form.one} {entry.id} is new, so say the tree it stands on in \`tree\`. Nothing changed.`, 0)
		end
		local module, tree = self:find(form.inside, entry.tree)
		if not tree then
			error(`The book has no {SECTIONS[form.inside].one} called {entry.tree}. Nothing changed.`, 0)
		end
		local indent = line_start(self:text(module), tree.at)
		self:add(module, tree, section, entry_text(section, new, `{indent}\t\t`))
	else
		local module, list = self:section(section)
		if not list then
			self:insert(Writing.MAIN, self:root(Writing.MAIN), `{section} = \{}`)
			module, list = self:section(section)
		end
		self:insert(module, list, entry_text(section, new, "\t\t"))
	end
	for name, list in lists do
		for _, one in ipairs(list) do
			local inner = table.clone(one)
			inner.tree = entry.id
			self:write(name, inner)
		end
	end
	return true
end

-- Adds an entry's text to a list inside another entry, making the list
-- when it has none.
function Book:add(module, home, name, text)
	local id = home.keys.id.value
	if not (home.keys[name] and home.keys[name].list) then
		self:insert(module, home, `{name} = \{}`)
		local _, grown = self:find(SECTIONS[name].inside, id)
		home = grown
	end
	self:insert(module, home.keys[name], text)
end

-- Takes an entry out. False when the book has none of that id.
function Book:remove(section, id)
	local module, node = self:find(section, id)
	if not node then
		return false
	end
	-- Its number is never given again, and nor are those of a tree's skills.
	local given = self:given()
	local last = if type(given.last) == "table" then given.last else {}
	local grew = false
	local function gone(of, n)
		if type(n) == "number" and n > (tonumber(last[of]) or 0) then
			last[of] = n
			grew = true
		end
	end
	gone(section, node.keys.n and node.keys.n.value)
	if section == "trees" then
		for _, tree in ipairs(given.trees) do
			for _, skill in ipairs(if tree.id == id and type(tree.skills) == "table" then tree.skills else {}) do
				gone("skills", skill.n)
			end
		end
	end
	if grew then
		local root = self:root(Writing.MAIN)
		if root.keys.last then
			self:splice(Writing.MAIN, root.keys.last.at, root.keys.last.stop, Literal.line(last))
		else
			self:insert(Writing.MAIN, root, `last = {Literal.line(last)}`)
		end
		module, node = self:find(section, id)
	end
	self:cut(module, node)
	return true
end

-- Moves the longest sections out while the book is too long for a module.
function Book:make_room()
	while #self:text(Writing.MAIN) > MOST_TEXT do
		local root = self:root(Writing.MAIN)
		local longest, name = nil, nil
		for _, key in ipairs(root.order) do
			local part = root.keys[key]
			if part.list and SECTIONS[key] and (not longest or part.stop - part.at > longest.stop - longest.at) then
				longest, name = part, key
			end
		end
		if not longest then
			break
		end
		local text = string.gsub(string.sub(self:text(Writing.MAIN), longest.at, longest.stop), "\n\t", "\n")
		local module = `{Writing.MAIN}_{name}`
		self.texts[module] = `-- The {name} of the game's \`{Writing.MAIN}\`.\nreturn {text}\n`
		self.roots[module] = nil
		self.changed[module] = true
		self:splice(Writing.MAIN, longest.at, longest.stop, `require(game.ReplicatedStorage.{module})`)
	end
	for name in self.changed do
		if #self:text(name) > 65536 then
			error(`{name} would be longer than a module may be, 64 KiB. Take something out of it first. Nothing changed.`, 0)
		end
	end
end

-- The edits that put what changed into the game.
function Book:edits()
	self:make_room()
	local names = {}
	for name in self.changed do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		return a > b
	end)
	local edits = {}
	for _, name in ipairs(names) do
		table.insert(edits, { edit = "replace_module", module = name, source = self:text(name) })
	end
	return edits
end

return Writing
