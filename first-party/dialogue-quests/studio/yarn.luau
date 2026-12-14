-- Reading Yarn Spinner stories written for other engines and older Yarn
-- versions as the Yarn Spinner 3 the game's dialogue files are, and
-- listing what a story holds for the story map.
--
-- The format is Yarn Spinner's, which is MIT-licensed; this is Cashel's
-- own reader, written from Yarn Spinner's public documentation, and
-- copies none of its code. What it changes, it says: the importer shows
-- the conversions when the import finishes.

local json = require("./json")
local util = require("./util")

local yarn = {}

-- Yarn's own commands, which no character lists.
local BUILT_IN = {
	["if"] = true,
	["elseif"] = true,
	["else"] = true,
	["endif"] = true,
	["set"] = true,
	["declare"] = true,
	["jump"] = true,
	["detour"] = true,
	["return"] = true,
	["stop"] = true,
	["wait"] = true,
	["once"] = true,
	["endonce"] = true,
	["local"] = true,
	["enum"] = true,
	["case"] = true,
	["endenum"] = true,
}
yarn.BUILT_IN = BUILT_IN

local function title_of(raw: string): string
	-- Letters (any alphabet), digits and _, starting with a letter or _.
	local title = string.gsub(raw, "[^%w_\128-\255]", "_")
	if title == "" then
		title = "Node"
	end
	if string.match(title, "^%d") then
		title = "N_" .. title
	end
	return title
end

--- A command's name as a character's `commands` lists it: lower-case
--- letters, digits and _, so `PlaySound` and `play-sound` are both
--- `play_sound`.
function yarn.command_name(raw: string): string
	local name = string.gsub(raw, "(%l)(%u)", "%1_%2")
	name = string.gsub(name, "(%u)(%u%l)", "%1_%2")
	name = string.lower(name)
	name = string.gsub(name, "[^a-z0-9_]", "_")
	name = string.gsub(name, "_+", "_")
	name = string.gsub(name, "^_", "")
	return name
end

-- The Yarn editor's JSON (Yarn 1's and the old web editor's): a list of
-- nodes with `title` and `body`, made into one .yarn file's text.
local function from_json(text: string): (string?, string?)
	local ok, value = pcall(json.decode, text)
	if not ok then
		return nil, "It looks like JSON but isn't: " .. tostring(value)
	end
	if type(value) == "table" and (value.projectFileVersion or value.sourceFiles) then
		return nil,
			"That is a .yarnproject, which lists a project's .yarn files. Import each .yarn file it names instead."
	end
	local nodes = value
	if type(value) == "table" and type(value.nodes) == "table" then
		nodes = value.nodes
	end
	if type(nodes) ~= "table" or #nodes == 0 then
		return nil, "That JSON isn't a Yarn editor's list of nodes, each with a title and a body."
	end
	local parts = {}
	for i, node in nodes do
		if type(node) ~= "table" or type(node.title) ~= "string" or util.trim(node.title) == "" then
			return nil, string.format("Node %d of the JSON has no title.", i)
		end
		if string.find(node.title, "[\r\n]") or (type(node.tags) == "string" and string.find(node.tags, "[\r\n]")) then
			return nil, string.format("Node %d needs its title and tags on one line each.", i)
		end
		if type(node.body) ~= "string" then
			return nil, string.format("Node %d of the JSON needs a text body.", i)
		end
		for _, line in util.lines(node.body) do
			if util.trim(line) == "===" then
				return nil, string.format("Node %d contains a node ending inside its body. Separate the JSON nodes.", i)
			end
		end
		table.insert(parts, "title: " .. node.title)
		if type(node.tags) == "string" and util.trim(node.tags) ~= "" then
			table.insert(parts, "tags: " .. util.trim(node.tags))
		end
		table.insert(parts, "---")
		table.insert(parts, node.body)
		table.insert(parts, "===")
	end
	return table.concat(parts, "\n") .. "\n", nil
end

-- The nodes of a .yarn file's text: {headers = {{key, value, raw}},
-- title, body = {lines}}, and the lines before the first node.
local function split(text: string)
	local nodes = {}
	local head = {}
	local current = nil
	local in_body = false
	for _, line in util.lines(text) do
		local bare = util.trim(line)
		if current == nil then
			if bare == "" or string.sub(bare, 1, 2) == "//" or string.sub(bare, 1, 1) == "#" then
				table.insert(head, line)
				continue
			end
			current = { headers = {}, body = {} }
			in_body = false
		end
		if not in_body then
			if bare == "---" then
				in_body = true
				current.opened = true
			elseif bare ~= "" then
				local key, value = string.match(line, "^%s*([%w_]+)%s*:%s*(.-)%s*$")
				table.insert(current.headers, { key = key, value = value, raw = line })
				if key == "title" then
					current.title = value
				end
			end
		elseif bare == "===" then
			table.insert(nodes, current)
			current = nil
		else
			table.insert(current.body, line)
		end
	end
	if current then
		-- A last node with no ===, as some editors write.
		table.insert(nodes, current)
	end
	return nodes, head
end

-- Every `$name` in `text`.
local function variables_in(text: string, into)
	for name in string.gmatch(text, "%$([%a_][%w_]*)") do
		into[name] = true
	end
end

-- What a value's words say its type is: number, bool, string or nil.
local function type_of(value: string): string?
	value = util.trim(value)
	if string.match(value, "^%-?%d+%.?%d*$") then
		return "number"
	elseif value == "true" or value == "false" then
		return "bool"
	elseif string.match(value, '^".*"$') then
		return "string"
	end
	return nil
end

local STARTS = { number = "0", bool = "false", string = '""' }

-- A writer's note must not grant a character a command or declare a
-- variable. Leave URLs and quoted arguments such as "a // b" intact.
local function without_comment(line: string): (string, string)
	if not string.find(line, "//", 1, true) then
		return line, ""
	end
	local quoted, escaped = false, false
	for i = 1, #line do
		local c = string.sub(line, i, i)
		if escaped then
			escaped = false
		elseif c == "\\" then
			escaped = true
		elseif c == '"' then
			quoted = not quoted
		elseif c == "/" and not quoted and string.sub(line, i + 1, i + 1) == "/"
			and (i == 1 or string.match(string.sub(line, i - 1, i - 1), "%s")) then
			return string.sub(line, 1, i - 1), string.sub(line, i)
		end
	end
	return line, ""
end

--- Reads `raw` (a .yarn file in Yarn 1, 2 or 3, or the Yarn editor's
--- JSON) as Yarn Spinner 3. `player_fields` names the story variables the
--- game's players give it, which need no declaring. Gives {text, nodes,
--- renamed = {{from, to}}, commands = {names}, declared = {names},
--- changes = {words}}, or nil and why.
function yarn.convert(raw: string, player_fields: { [string]: boolean }?)
	player_fields = player_fields or {}
	local text = raw
	if string.sub(text, 1, 3) == "\239\187\191" then
		text = string.sub(text, 4)
	end
	text = string.gsub(text, "\r\n?", "\n")
	local changes = {}
	local first = string.sub(util.trim(text), 1, 1)
	if first == "[" or first == "{" then
		local made, why = from_json(text)
		if not made then
			return nil, why
		end
		text = made
		table.insert(changes, "read the Yarn editor's JSON as a .yarn file")
	end
	local nodes, head = split(text)
	if #nodes == 0 then
		return nil, "There are no nodes in it: a node is `title: Name`, a line `---`, its lines and `===`."
	end
	for i, node in nodes do
		local has_title = false
		for _, header in node.headers do
			if header.key == "title" then
				if has_title then
					return nil, string.format("Node %d has more than one title header.", i)
				end
				has_title = true
			end
		end
		if not node.opened then
			return nil,
				string.format(
					"Node %d%s has no `---` line before its lines: a node is `title: Name`, a line `---`, its lines and `===`.",
					i,
					if node.title then " (" .. node.title .. ")" else ""
				)
		end
	end

	-- Titles Cashel reads: letters, digits and _, no two the same.
	local renamed = {}
	local rename = {}
	local seen = {}
	local claimed = {}
	for i, node in nodes do
		local old = node.title
		if old == nil or util.trim(old) == "" then
			old = "Node_" .. i
			table.insert(node.headers, 1, { key = "title", value = old, raw = "title: " .. old })
			table.insert(changes, string.format("gave node %d the title %s", i, old))
		end
		local new = title_of(util.trim(old))
		-- Yarn 3's node groups share one title, each node with a `when:`
		-- header, and a jump to it picks one as it plays: they keep it.
		local when = false
		for _, header in node.headers do
			if header.key == "when" then
				when = true
			end
		end
		local grouped = when and seen[rename[old] or new] == old
		if grouped then
			new = rename[old] or new
		end
		if not grouped then
			local base, n = new, 1
			while seen[new] do
				n += 1
				new = base .. "_" .. n
			end
			seen[new] = if when then old else true
		end
		-- Jumps to a title go to its first node, never to a copy renamed
		-- because the title was taken.
		local first = not claimed[util.trim(old)]
		claimed[util.trim(old)] = true
		if new ~= old then
			if first then
				rename[old] = new
			end
			if not grouped then
				table.insert(renamed, { from = old, to = new, copy = not first })
			end
		end
		node.title = new
		for _, header in node.headers do
			if header.key == "title" then
				header.raw = "title: " .. new
				header.value = new
			end
		end
	end
	local function to(name: string): string
		return rename[name] or rename[util.trim(name)] or name
	end

	local commands = {}
	local command_list = {}
	local declared = {}
	local used = {}
	local types = {}
	local bare_conditions = {}
	local options_made, links_made, else_ifs, locals = 0, 0, 0, 0
	local commands_renamed = {}

	for _, node in nodes do
		local body = {}
		local links = {}
		local function link_comment(link)
			return if link.comment == "" then "" else " " .. link.comment
		end
		local function flush_links()
			if #links == 0 then
				return
			end
			-- A lone [[Node]] goes there; [[Text|Node]] lines are options.
			if #links == 1 and links[1].text == nil then
				table.insert(body, links[1].indent .. "<<jump " .. to(links[1].node) .. ">>" .. link_comment(links[1]))
				links_made += 1
			else
				for _, link in links do
					table.insert(body, link.indent .. "-> " .. (link.text or link.node) .. link_comment(link))
					table.insert(body, link.indent .. "    <<jump " .. to(link.node) .. ">>")
					options_made += 1
				end
			end
			links = {}
		end
		for _, line in node.body do
			local comment
			line, comment = without_comment(line)
			local indent, rest = string.match(line, "^(%s*)(.*)$")
			-- Yarn 1's links: [[Text|Node]] and [[Node]], one a line.
			local inside = string.match(rest, "^%[%[(.-)%]%]%s*$")
			if inside then
				local words, target = string.match(inside, "^(.-)|(.*)$")
				if target then
					table.insert(links, { indent = indent, text = util.trim(words), node = util.trim(target), comment = comment })
				else
					table.insert(links, { indent = indent, node = util.trim(inside), comment = comment })
				end
				continue
			end
			flush_links()
			-- <<else if>> is Yarn 3's <<elseif>>.
			line = string.gsub(line, "<<%s*else%s+if%s", function()
				else_ifs += 1
				return "<<elseif "
			end)
			-- <<local>> is kept for a later Yarn: a declared variable does.
			line = string.gsub(line, "<<%s*local%s+%$([%a_][%w_]*)%s*=%s*(.-)%s*>>", function(name, value)
				locals += 1
				local kind = type_of(value)
				if kind then
					types[name] = types[name] or kind
				end
				return "<<set $" .. name .. " to " .. value .. ">>"
			end)
			-- Jumps and visits name nodes by their new titles.
			line = string.gsub(line, "<<(%s*)(jump)(%s+)([^>{]-)(%s*)>>", function(a, w, b, name, c)
				return "<<" .. a .. w .. b .. to(name) .. c .. ">>"
			end)
			line = string.gsub(line, "<<(%s*)(detour)(%s+)([^>{]-)(%s*)>>", function(a, w, b, name, c)
				return "<<" .. a .. w .. b .. to(name) .. c .. ">>"
			end)
			line = string.gsub(line, '(visited_?c?o?u?n?t?%s*%(%s*")([^"]*)("%s*%))', function(a, name, b)
				return a .. to(name) .. b
			end)
			-- Commands: their names as a character's list writes them.
			line = string.gsub(line, "<<(%s*)([%a_][%w_%-]*)", function(space, word)
				if BUILT_IN[word] or BUILT_IN[string.lower(word)] then
					return "<<" .. space .. string.lower(word)
				end
				local name = yarn.command_name(word)
				if name ~= word then
					commands_renamed[word] = name
				end
				if not commands[name] then
					commands[name] = true
					table.insert(command_list, name)
				end
				return "<<" .. space .. name
			end)
			-- What the variables are, from how they are used.
			variables_in(line, used)
			for name, value in string.gmatch(line, "<<%s*declare%s+%$([%a_][%w_]*)%s*=?t?o?%s*(.-)%s*>>") do
				declared[name] = true
				local _ = value
			end
			for name, value in string.gmatch(line, "<<%s*set%s+%$([%a_][%w_]*)%s*[%+%-%*/%%]?=%s*(.-)%s*>>") do
				local kind = type_of(value)
				if kind then
					types[name] = types[name] or kind
				end
			end
			for name, value in string.gmatch(line, "<<%s*set%s+%$([%a_][%w_]*)%s+to%s+(.-)%s*>>") do
				local kind = type_of(value)
				if kind then
					types[name] = types[name] or kind
				end
			end
			for name, value in string.gmatch(line, "%$([%a_][%w_]*)%s*[=!<>]=?%s*([^%s>)]+)") do
				local kind = type_of(value)
				if kind then
					types[name] = types[name] or kind
				end
			end
			for name in string.gmatch(line, "<<%s*if%s+!?n?o?t?%s*%$([%a_][%w_]*)%s*>>") do
				bare_conditions[name] = true
			end
			table.insert(body, line .. comment)
		end
		flush_links()
		node.body = body
	end

	-- Declare what isn't declared, a player's field or the game's.
	local to_declare = {}
	for name in used do
		if not declared[name] and not player_fields[name] then
			local kind = types[name] or (if bare_conditions[name] then "bool" else nil)
			if kind then
				table.insert(to_declare, { name = name, kind = kind })
			end
		end
	end
	table.sort(to_declare, function(a, b)
		return a.name < b.name
	end)
	if #to_declare > 0 then
		local lines = {}
		for _, d in to_declare do
			table.insert(lines, "<<declare $" .. d.name .. " = " .. STARTS[d.kind] .. ">>")
		end
		for _, line in nodes[1].body do
			table.insert(lines, line)
		end
		nodes[1].body = lines
	end

	-- Put the file back together.
	local out = {}
	for _, line in head do
		table.insert(out, line)
	end
	local titles = {}
	for _, node in nodes do
		for _, header in node.headers do
			table.insert(out, header.raw)
		end
		table.insert(out, "---")
		for _, line in node.body do
			table.insert(out, line)
		end
		table.insert(out, "===")
		table.insert(titles, node.title)
	end

	for _, r in renamed do
		if r.copy then
			table.insert(
				changes,
				string.format("renamed another node called %s to %s, as titles don't repeat; jumps to %s go to the first", r.from, r.to, r.from)
			)
		else
			table.insert(changes, string.format("renamed node %s to %s, and every jump to it", r.from, r.to))
		end
	end
	if options_made > 0 then
		table.insert(changes, string.format("made %d Yarn 1 [[link]] choice(s) into -> options", options_made))
	end
	if links_made > 0 then
		table.insert(changes, string.format("made %d Yarn 1 [[link]](s) into <<jump>>", links_made))
	end
	if else_ifs > 0 then
		table.insert(changes, string.format("wrote %d <<else if>> as <<elseif>>", else_ifs))
	end
	if locals > 0 then
		table.insert(changes, string.format("wrote %d <<local>> as <<set>>", locals))
	end
	local renamed_commands = {}
	for from, name in commands_renamed do
		table.insert(renamed_commands, from .. " as " .. name)
	end
	table.sort(renamed_commands)
	if #renamed_commands > 0 then
		table.insert(changes, "named commands as a character lists them: " .. util.join(renamed_commands))
	end
	local declares = {}
	for _, d in to_declare do
		table.insert(declares, "$" .. d.name)
	end
	if #declares > 0 then
		table.insert(changes, "declared " .. util.join(declares) .. " at the start of " .. titles[1])
	end
	table.sort(command_list)
	return {
		text = table.concat(out, "\n") .. "\n",
		nodes = titles,
		renamed = renamed,
		commands = command_list,
		declared = declares,
		changes = changes,
	}
end

--- What one .yarn file holds, for the story map: each node's title, its
--- lines, its options, the nodes it jumps to, the commands it runs and who
--- speaks.
function yarn.outline(text: string)
	local nodes = split(string.gsub(text, "\r\n?", "\n"))
	local out = {}
	for _, node in nodes do
		local info = {
			title = node.title or "?",
			lines = 0,
			options = 0,
			jumps = {},
			commands = {},
			speakers = {},
			tags = nil,
		}
		for _, header in node.headers do
			if header.key == "tags" then
				info.tags = header.value
			end
		end
		local speakers = {}
		for _, line in node.body do
			local bare = util.trim((without_comment(line)))
			if bare == "" or string.sub(bare, 1, 2) == "//" then
				continue
			end
			if string.sub(bare, 1, 2) == "->" then
				info.options += 1
			elseif string.sub(bare, 1, 2) ~= "<<" then
				info.lines += 1
				local who = string.match(bare, "^([^:<>%[%]{}#]+):%s")
				if who and not speakers[util.trim(who)] then
					speakers[util.trim(who)] = true
					table.insert(info.speakers, util.trim(who))
				end
			end
			for inside in string.gmatch(bare, "<<(.-)>>") do
				local word, rest = string.match(inside, "^%s*([%a_][%w_%-]*)%s*(.*)$")
				if not word then
					continue
				end
				if word == "jump" or word == "detour" then
					-- `<<jump {$where}>>` goes to a node chosen as it plays.
					local target = string.match(rest, "^([^%s{][^%s]*)")
					if target and not util.has(info.jumps, target) then
						table.insert(info.jumps, target)
					end
				elseif not BUILT_IN[word] and not util.has(info.commands, word) then
					table.insert(info.commands, word)
				end
			end
		end
		table.insert(out, info)
	end
	return out
end

return yarn
