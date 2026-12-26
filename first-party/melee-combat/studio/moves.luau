-- The combo editor's drawing: a move set as a node graph and back again.
-- Start and each move are a node, and each follow-up a row of its node with
-- a wire to the move it leads to. A number left blank is the shape's own.
local Core = require("game/core")

local Moves = {}

local max = math.max

-- The four kinds of move node, by the shapes each offers.
Moves.FAMILIES = {
	{ id = "punch", label = "Punch", shapes = { "jab", "cross", "hook", "uppercut", "elbow", "flurry" } },
	{ id = "kick", label = "Kick", shapes = { "kick", "roundhouse", "knee", "sweep", "stomp", "dive" } },
	{ id = "weapon", label = "Weapon", shapes = { "slash", "backslash", "rising", "overhead", "thrust", "spin", "slam" } },
	{ id = "body", label = "Body or beast", shapes = { "bash", "tackle", "swipe", "bite", "pounce" } },
}
local FAMILY = {}
for _, family in ipairs(Moves.FAMILIES) do
	for _, shape in ipairs(family.shapes) do
		FAMILY[shape] = family.id
	end
end
Moves.FAMILY = FAMILY

-- The styles whose moves use a kind of blow, in the order they are listed.
function Moves.used_by(shape)
	local styles = {}
	for _, style in ipairs(Core.STYLE_ORDER) do
		local set = Core.set_for(style, "")
		for _, name in ipairs(set.order) do
			if set.moves[name].shape == shape then
				styles[#styles + 1] = style
				break
			end
		end
	end
	return styles
end

-- The moves of a set that "jab, cross, hook" names, or none when it names
-- one the set hasn't, as after it changed.
function Moves.named(set, text)
	local names = {}
	for name in string.gmatch(text or "", "[^%s,]+") do
		if set.moves[name] == nil then
			return {}
		end
		names[#names + 1] = name
	end
	return names
end

-- Some of a set's moves as a set of their own, each following the last on
-- light. A routine that only presses light then throws them in that order,
-- even those that wait for a parry or a run in the whole set.
function Moves.alone(set, names)
	local alone = { start = {}, order = {}, moves = {} }
	local links = alone.start
	for i, name in ipairs(names) do
		-- A string may use a move twice.
		local as = if alone.moves[name] then string.sub(name, 1, 20) .. "_" .. i else name
		alone.order[i] = as
		alone.moves[as] = { shape = set.moves[name].shape, own = set.moves[name].own, links = {} }
		links[1] = { when = {}, button = "light", to = as }
		links = alone.moves[as].links
	end
	return Core.write(alone)
end

-- TO A GRAPH -----------------------------------------------------------

-- How far along a string each move comes: the plain presses first, then
-- whatever only happens after a dodge, a parry or a run.
local function depths(set)
	local deep, most = {}, 0
	local function spread(plain)
		local queue = {}
		local function reach(links, at)
			for _, link in ipairs(links) do
				if deep[link.to] == nil and (not plain or #link.when == 0) then
					deep[link.to] = at
					most = max(most, at)
					queue[#queue + 1] = link.to
				end
			end
		end
		reach(set.start, 1)
		for _, name in ipairs(set.order) do
			if deep[name] and not plain then
				reach(set.moves[name].links, deep[name] + 1)
			end
		end
		local i = 1
		while queue[i] do
			reach(set.moves[queue[i]].links, deep[queue[i]] + 1)
			i += 1
		end
	end
	spread(true)
	spread(false)
	for _, name in ipairs(set.order) do
		if deep[name] == nil then
			deep[name] = most + 1
		end
	end
	return deep
end

local WIDE, ROW, HEAD, GAP = 300, 26, 84, 28

-- Where each move goes: a column for each step of a string, and in it near
-- the moves that lead there, so wires cross as little as they can.
local function layout(set)
	local deep = depths(set)
	local columns = {}
	for _, name in ipairs(set.order) do
		local at = deep[name]
		columns[at] = columns[at] or {}
		table.insert(columns[at], name)
	end
	local spots = { start = { 0, 0 } }
	local function tall(links)
		return HEAD + ROW * #links
	end
	local rank = {}
	for at = 1, #set.order + 1 do
		local column = columns[at]
		if column then
			for i, name in ipairs(column) do
				local sum, n = 0, 0
				local function from(links, y)
					for row, link in ipairs(links) do
						if link.to == name then
							sum += y + HEAD + ROW * row
							n += 1
						end
					end
				end
				from(set.start, 0)
				for _, other in ipairs(set.order) do
					if spots[other] then
						from(set.moves[other].links, spots[other][2])
					end
				end
				rank[name] = (if n > 0 then sum / n else 1e6) + i / 1000
			end
			table.sort(column, function(a, b)
				return rank[a] < rank[b]
			end)
			local y = 0
			for _, name in ipairs(column) do
				spots[name] = { at * WIDE, y }
				y += tall(set.moves[name].links) + GAP
			end
			-- Each column is centred on the first.
			local mid = (tall(set.start) - y) / 2
			for _, name in ipairs(column) do
				spots[name][2] = math.floor(spots[name][2] + max(mid, -600) + 0.5)
			end
		end
	end
	return spots
end

local function rows_of(links)
	local rows = {}
	for i, link in ipairs(links) do
		rows[i] = { on = (string.gsub(Core.link_words(link), "%+", " ")) }
	end
	return rows
end

-- A move set drawn as one graph.
function Moves.graph(set, id, title)
	local spots = layout(set)
	local nodes, wires = {}, {}
	local function join(from, links)
		for i, link in ipairs(links) do
			wires[#wires + 1] = { from = from, out = "links." .. i - 1, to = "m_" .. link.to, ["in"] = "in" }
		end
	end
	nodes[1] = { id = "start", kind = "start", x = 0, y = 0, values = { links = rows_of(set.start) } }
	join("start", set.start)
	for _, name in ipairs(set.order) do
		local move = set.moves[name]
		local base = Core.SHAPES[move.shape]
		local values = { name = name, shape = move.shape, links = rows_of(move.links), adds = {}, drops = {} }
		for _, row in ipairs(Core.NUMBERS) do
			local own = move.own[row[1]]
			if own ~= nil and own ~= base[row[1]] then
				values[row[1]] = own
			end
		end
		for _, row in ipairs(Core.FLAGS) do
			local own = move.own[row[1]]
			if own == true and not base[row[1]] then
				table.insert(values.adds, row[2])
			elseif own == false and base[row[1]] then
				table.insert(values.drops, row[2])
			end
		end
		values.clip, values.sound = move.own.clip or "", move.own.sound or ""
		local spot = spots[name]
		nodes[#nodes + 1] = { id = "m_" .. name, kind = FAMILY[move.shape], x = spot[1], y = spot[2], values = values }
		join("m_" .. name, move.links)
	end
	return { id = id, title = title, nodes = nodes, wires = wires, groups = {}, notes = {}, marks = {} }
end

-- AND BACK -------------------------------------------------------------

-- The graph with this id, or the first one, of what the editor keeps.
function Moves.find(document, id)
	local graphs = type(document) == "table" and document.graphs or {}
	for _, graph in ipairs(graphs) do
		if graph.id == id then
			return graph
		end
	end
	return if id == nil or id == "" then graphs[1] else nil
end

-- A graph as the text a fighter keeps, which node each move is, and what
-- the drawing itself has wrong: a follow-up with no wire, two moves of one
-- name. `Core.read` finds the rest.
function Moves.text(graph)
	local problems, ids, names, taken = {}, {}, {}, { start = true }
	local function wrong(node, words, tone, port)
		problems[#problems + 1] = { node = node, port = port, words = words, tone = tone or "red" }
	end
	local start
	for i, node in ipairs(graph.nodes or {}) do
		if node.kind == "start" then
			start = start or node
		else
			local values = node.values or {}
			local name = string.lower(tostring(values.name or ""))
			name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
			name = string.sub((string.gsub(string.gsub(name, "[%s/%.]+", "_"), "[^a-z0-9_%-]", "")), 1, 24)
			if name == "" or not Core.is_name(name) then
				name = values.shape or "move"
			end
			local whole, n = name, 1
			while taken[name] do
				n += 1
				name = string.sub(whole, 1, 20) .. "_" .. n
			end
			if n > 1 then
				wrong(node.id, "Another move is called " .. whole .. ", so this one is " .. name .. ".", "yellow")
			end
			taken[name], names[node.id], ids[name] = true, name, node.id
		end
	end
	local to = {}
	for _, wire in ipairs(graph.wires or {}) do
		to[wire.from .. " " .. wire.out] = wire.to
	end
	local function links(node)
		local out = {}
		for i, row in ipairs((node.values or {}).links or {}) do
			local port = "links." .. i - 1
			local target = names[to[node.id .. " " .. port] or ""]
			local on = string.gsub(string.lower(tostring(row.on or "")), "[%s%+,]+", "+")
			on = string.gsub(string.gsub(on, "^%+", ""), "%+$", "")
			if on == "" then
				wrong(node.id, "This follow-up says no button. Write light, heavy or special, such as hit heavy.", "red", port)
			elseif target == nil then
				wrong(node.id, (string.gsub(on, "%+", " ")) .. " leads nowhere yet. Join it to a move.", "yellow", port)
			else
				out[#out + 1] = on .. " " .. target
			end
		end
		return table.concat(out, ", ")
	end
	local entries = {}
	if start then
		entries[1] = "start: " .. links(start)
		ids.start = start.id
	else
		wrong(nil, "There is no Start. Add one and join it to the first moves.")
	end
	local flags = {}
	for _, row in ipairs(Core.FLAGS) do
		flags[row[2]] = row[1]
	end
	for _, node in ipairs(graph.nodes or {}) do
		local name = names[node.id]
		if name then
			local values = node.values or {}
			local words = { name .. ": " .. (values.shape or "jab") }
			for _, row in ipairs(Core.NUMBERS) do
				local value = tonumber(values[row[1]])
				if value then
					words[#words + 1] = row[1] .. " " .. Core.plain(value)
				end
			end
			for _, label in ipairs(values.adds or {}) do
				words[#words + 1] = flags[label]
			end
			for _, label in ipairs(values.drops or {}) do
				words[#words + 1] = "not " .. (flags[label] or "down")
			end
			for _, key in ipairs({ "clip", "sound" }) do
				local value = string.gsub(tostring(values[key] or ""), '[";\n]', "")
				if string.find(value, "%S") then
					words[#words + 1] = key .. ' "' .. value .. '"'
				end
			end
			local line = table.concat(words, " ")
			local follow = links(node)
			entries[#entries + 1] = if follow ~= "" then line .. " > " .. follow else line
		end
	end
	return table.concat(entries, ";\n"), ids, problems
end

return Moves
