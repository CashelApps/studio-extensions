-- A quest as a drawing and back: the graph a person edits (nodes with
-- plain values, and wires between their ways on) read into a loosely
-- written quest for `quest.read`, and a quest laid out as such a graph.
--
-- A graph: { id, title, nodes = { { id, kind, x, y, values } },
--            wires = { { from, out, to, ["in"] } }, groups, notes, marks }
--
-- Like every file in `core`, it knows nothing of Cashel.

local quest = require("./quest")
local words = require("./words")

local graph = {}

-- The words the drawing shows for each way a quest starts, and so on.
local BY = {
	talk = "By talking to them",
	near = "By coming near them",
	by_itself = "By itself, once its conditions are met",
	asked = "When something asks for it",
}
local AGAIN = { after_fail = "If it failed", always = "Always", never = "Never" }
local OUTCOME = { passed = "Done", failed = "Failed" }

local function key_of(list, value: any): string?
	for key, shown in list do
		if shown == value or key == value then
			return key
		end
	end
	return nil
end

--- The graph's quest, loosely written, and which node each of its steps
--- came from: by the step's place in `steps`. Node ids the drawing made
--- itself (n1, n2) give way to the step's name, so an ending called "The
--- Mill Burns" is the_mill_burns to other quests, and a graph's own id (g1)
--- gives way to the quest's title.
function graph.read(one)
	local start = nil
	local steps = {}
	local from = {}
	local names = {}
	local taken = {}
	local on = {}
	for _, wire in one.wires or {} do
		on[wire.from .. " " .. wire.out] = wire.to
	end
	for _, node in one.nodes or {} do
		if node.kind == "start" then
			start = start or node
			continue
		end
		local title = node.values and node.values.title
		local id = node.id
		if string.match(id, "^n%d+$") and type(title) == "string" and words.trim(title) ~= "" then
			id = quest.id_of(title, 24)
		end
		local base = id
		local copy = 2
		while taken[id] do
			id = string.sub(base, 1, 21) .. "_" .. copy
			copy += 1
		end
		taken[id] = true
		names[node.id] = id
	end

	local function to(node, port: string): string?
		local there = on[node.id .. " " .. port]
		return there and names[there]
	end
	-- A way on that the drawing leaves open must not fall to the step
	-- below, as one written without `next` does.
	local NOWHERE = quest.NOWHERE
	for _, node in one.nodes or {} do
		if node.kind == "start" then
			continue
		end
		local v = node.values or {}
		local step = { id = names[node.id], kind = node.kind, title = v.title, note = v.note }
		if node.kind == "objective" then
			step.tasks = v.tasks or ""
			step.any = v.any
			step.lines = v.lines
			step.seconds = v.seconds
			step.next = to(node, "next") or NOWHERE
			step.late = to(node, "late")
		elseif node.kind == "choice" then
			step.who = v.who
			step.asks = v.asks
			step.options = {}
			for n, option in v.options or {} do
				table.insert(step.options, {
					words = option.words or "",
					reply = option.reply,
					needs = option.needs,
					changes = option.changes,
					next = to(node, "options." .. (n - 1)) or NOWHERE,
				})
			end
		elseif node.kind == "race" then
			step.routes = {}
			for n, route in v.routes or {} do
				table.insert(step.routes, { task = route.task or "", next = to(node, "routes." .. (n - 1)) or NOWHERE })
			end
		elseif node.kind == "check" then
			step.cases = {}
			for n, case in v.cases or {} do
				table.insert(step.cases, { test = case.test or "", next = to(node, "cases." .. (n - 1)) or NOWHERE })
			end
			step.otherwise = to(node, "otherwise") or NOWHERE
		elseif node.kind == "change" then
			step.changes = v.changes
			step.next = to(node, "next") or NOWHERE
		elseif node.kind == "ending" then
			step.outcome = key_of(OUTCOME, v.outcome)
			step.says = v.says
			step.lines = v.lines
			step.changes = v.changes
		end
		table.insert(steps, step)
		from[step.id] = node.id
	end

	-- The step the start leads to comes first.
	local first = start and to(start, "next")
	for n, step in steps do
		if step.id == first and n > 1 then
			table.insert(steps, 1, table.remove(steps, n))
			break
		end
	end
	local v = start and start.values or {}
	local loose = {
		id = if string.match(one.id or "", "^g%d+$") then nil else one.id,
		title = one.title,
		about = v.about,
		together = v.together,
		again = key_of(AGAIN, v.again),
		hints = v.hints,
		fails = v.fails,
		start = {
			by = key_of(BY, v.by) or "talk",
			who = v.who,
			reach = v.reach,
			needs = v.needs,
			offer = v.offer,
			yes = v.yes,
			no = v.no,
			accepted = v.accepted,
			declined = v.declined,
			waiting = v.waiting,
			later = v.later,
		},
		steps = steps,
	}
	return loose, from, start, first ~= nil
end

-- Laying out -------------------------------------------------------------

local ACROSS = 340
local GAP = 40

local function lines_in(text: string?): number
	local n = 0
	for line in string.gmatch((text or "") .. "\n", "(.-)\n") do
		n += math.max(1, math.ceil(#line / 34))
	end
	return n
end

local function height(node): number
	local v = node.values
	local body = v.tasks or v.asks or v.offer or v.says or v.changes
	local rows = v.options or v.routes or v.cases or {}
	return 96 + 20 * math.min(3, lines_in(body)) + 28 * #rows
end

--- `q` as a graph. Nodes that `old` (the graph it was drawn from) still
--- has keep their places, and so do its groups and notes; the rest are
--- laid out left to right, as a player would come to them. `unread` is
--- what `quest.read` couldn't read of it, kept as it was written so it can
--- be put right in the drawing.
function graph.write(q, old, unread)
	unread = unread or {}
	local function join(list, write): string
		local out = {}
		local kept = unread[list or {}] or {}
		local at = 1
		for n, item in list or {} do
			while kept[at] and kept[at].after < n do
				table.insert(out, kept[at].text)
				at += 1
			end
			table.insert(out, write(item))
		end
		for n = at, #kept do
			table.insert(out, kept[n].text)
		end
		return table.concat(out, "\n")
	end
	local function said(list, who: string?): string
		return if unread[list] then unread[list][1].text else words.write_lines(list, who)
	end
	local function only(holder, part, write): string
		return if part then write(part) elseif unread[holder] then unread[holder][1].text else ""
	end
	local start_values = {
		by = BY[q.start.by],
		reach = q.start.reach or quest.NEAR,
		about = q.about or "",
		offer = said(q.start.offer, q.start.who),
		yes = q.start.yes or quest.YES,
		no = q.start.no or quest.NO,
		accepted = said(q.start.accepted, q.start.who),
		declined = said(q.start.declined, q.start.who),
		waiting = said(q.start.waiting, q.start.who),
		later = said(q.start.later, q.start.who),
		needs = "",
		together = q.together,
		again = AGAIN[q.again],
		hints = q.hints,
		fails = "",
	}
	if q.start.who then
		start_values.who = q.start.who
	end
	start_values.needs = join(q.start.needs, words.write_test)
	start_values.fails = join(q.fails, quest.write_fail)

	-- Named for its quest, so a link to it opens the right drawing.
	local nodes = { { id = string.sub("start_" .. q.id, 1, 48), kind = "start", values = start_values } }
	local wires = {}
	local function wire(from: string, out: string, to: string?)
		if to then
			table.insert(wires, { from = from, out = out, to = to, ["in"] = "in" })
		end
	end
	wire(nodes[1].id, "next", q.steps[1] and q.steps[1].id)
	for _, step in q.steps do
		local v = {}
		if step.kind ~= "check" and step.kind ~= "change" then
			v.title = step.title or ""
		end
		if step.kind ~= "check" and step.kind ~= "ending" then
			v.note = step.note or ""
		end
		if step.kind == "objective" then
			v.tasks = join(step.tasks, words.write_task)
			v.any = step.any
			v.lines = said(step.lines)
			v.seconds = step.seconds or 0
		elseif step.kind == "choice" then
			if step.who then
				v.who = step.who
			end
			v.asks = said(step.asks, step.who)
			v.options = {}
			for _, option in step.options do
				table.insert(v.options, {
					words = option.words,
					reply = said(option.reply, step.who),
					changes = join(option.changes, words.write_change),
					needs = join(option.needs, words.write_test),
				})
			end
		elseif step.kind == "race" then
			v.routes = {}
			for _, route in step.routes do
				table.insert(v.routes, { task = only(route, route.task, words.write_task) })
			end
		elseif step.kind == "check" then
			v.cases = {}
			for _, case in step.cases do
				table.insert(v.cases, { test = only(case, case.test, words.write_test) })
			end
		elseif step.kind == "change" then
			v.changes = join(step.changes, words.write_change)
		elseif step.kind == "ending" then
			v.outcome = OUTCOME[step.outcome]
			v.says = step.says or ""
			v.lines = said(step.lines, q.start.who)
			v.changes = join(step.changes, words.write_change)
		end
		table.insert(nodes, { id = step.id, kind = step.kind, values = v })
		for _, way in quest.ways(step) do
			wire(step.id, way.port, way.next)
		end
	end

	-- How far along each step is: the longest way there, not counting a
	-- way back.
	local by_id = {}
	for _, node in nodes do
		by_id[node.id] = node
	end
	local ways = {}
	for _, one in wires do
		ways[one.from] = ways[one.from] or {}
		table.insert(ways[one.from], one.to)
	end
	local column = {}
	local walking = {}
	local order = {}
	local function walk(id: string, at: number)
		if walking[id] or (column[id] or -1) >= at then
			return
		end
		if not column[id] then
			table.insert(order, id)
		end
		column[id] = at
		walking[id] = true
		for _, on in ways[id] or {} do
			walk(on, at + 1)
		end
		walking[id] = nil
	end
	walk(nodes[1].id, 0)
	local last = 0
	for _, at in column do
		last = math.max(last, at)
	end
	for _, node in nodes do
		if not column[node.id] then
			column[node.id] = last + 1
			table.insert(order, node.id)
		end
	end

	-- Each column from top to bottom in the order a player could come to
	-- its steps, as near as it can to the middle of the steps before it.
	local before = {}
	for _, one in wires do
		if column[one.from] < column[one.to] then
			before[one.to] = before[one.to] or {}
			table.insert(before[one.to], one.from)
		end
	end
	local columns = {}
	for _, id in order do
		local at = column[id]
		columns[at] = columns[at] or {}
		table.insert(columns[at], id)
	end
	for at = 0, last + 1 do
		local ids = columns[at] or {}
		local total = -GAP
		local middle, from = 0, 0
		for _, id in ids do
			total += height(by_id[id]) + GAP
			for _, was in before[id] or {} do
				middle += by_id[was].y + height(by_id[was]) / 2
				from += 1
			end
		end
		local y = (if from > 0 then middle / from else height(nodes[1]) / 2) - total / 2
		for _, id in ids do
			local node = by_id[id]
			node.x = at * ACROSS
			node.y = math.floor(y / 10 + 0.5) * 10
			y += height(node) + GAP
		end
	end

	local places = {}
	if old then
		local _, from, start = graph.read(old)
		for _, node in old.nodes or {} do
			places[node.id] = node
		end
		for step, node in from do
			places[step] = places[node]
		end
		places[nodes[1].id] = start
	end
	local out = {
		id = q.id,
		title = q.title,
		nodes = nodes,
		wires = wires,
		groups = (old and old.groups) or {},
		notes = (old and old.notes) or {},
		marks = {},
	}
	for _, node in nodes do
		local was = places[node.id]
		if was then
			node.x = was.x
			node.y = was.y
		end
	end
	return out
end

return graph
