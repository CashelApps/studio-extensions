-- A quest as plain data, whatever made it (the graph, the quick form or
-- the assistant) and whatever engine plays it. `read` takes a loosely
-- written quest and gives the whole one; `check` says what would stop it
-- working; `endings` finds a way to each ending.
--
-- A quest:
--   { format = 1, id, title, about?, together, again, hints, start, fails,
--     steps }, `hints` saying whether people show how they take an answer
--   start: { by = "talk" | "near" | "by_itself" | "asked",
--            who?, reach?, needs = {tests}, yes, no, offer, accepted,
--            declined, waiting, later = {lines} }: what they say to offer
--            it, once it is taken or turned down, while it goes on, and
--            after it is done
-- Its steps, the first of which it starts at, each { id, kind, ... }:
--   objective: { title?, tasks, any, lines, note?, seconds?, next, late? }
--   choice:    { title?, who, asks = {lines}, note?,
--                options = { { words, reply = {lines}, needs, changes, next } } }
--   race:      { title?, note?, routes = { { task, next } } }
--   check:     { cases = { { test, next } }, otherwise }
--   change:    { changes, note?, next }
--   ending:    { title, outcome = "passed" | "failed", says?, lines, changes }
-- Tasks, tests, changes and lines are what `words` reads.
--
-- Like every file in `core`, it knows nothing of Cashel.

local words = require("./words")

local quest = {}

quest.FORMAT = 1
quest.MOST_STEPS = 30
quest.MOST_TASKS = 4
quest.MOST_BRANCHES = 4
quest.MOST_CHANGES = 6
quest.MOST_FAILS = 6
quest.MOST_NOTES = 24
quest.MOST_ID = 28

--- What a step's `next` says when it leads nowhere yet, where leaving it
--- out means the step below.
quest.NOWHERE = "-"
--- The two answers to an offer, for a quest that gives none of its own.
--- Every quest is read without them, so a drawing that shows them and a
--- quest that leaves them out are the same quest.
quest.YES = "I'll do it."
quest.NO = "Not now."
--- How near a player comes to start a quest that says no distance.
quest.NEAR = 3

quest.KINDS = { "objective", "choice", "race", "check", "change", "ending" }

local STARTS = { talk = true, near = true, by_itself = true, asked = true }
local AGAIN = { never = true, after_fail = true, always = true }

--- `text` as an id: lower-case letters, digits and _, from a letter.
function quest.id_of(text: string, most: number?): string
	local id = string.gsub(string.lower(text), "'", "")
	id = string.gsub(id, "[^a-z0-9]+", "_")
	id = string.gsub(string.gsub(id, "^_+", ""), "_+$", "")
	if not string.match(id, "^[a-z]") then
		id = string.gsub("q_" .. id, "_+$", "")
	end
	return (string.gsub(string.sub(id, 1, most or quest.MOST_ID), "_+$", ""))
end

-- Reading ----------------------------------------------------------------

local function text_of(value: any): string?
	if type(value) == "number" then
		value = tostring(value)
	end
	if type(value) ~= "string" then
		return nil
	end
	value = words.trim((string.gsub(value, "[\r\n]+", " ")))
	return if value ~= "" then value else nil
end

-- The words of `value`, or nothing when they are only `usual`.
local function other_than(usual: string, value: any): string?
	local text = text_of(value)
	return if text ~= usual then text else nil
end

--- The items of `value`: a list as it is, or the lines of a text.
local function items(value: any): { any }
	if type(value) == "table" then
		if value[1] ~= nil then
			return value
		end
		-- One thing given on its own, or an empty list.
		return if next(value) ~= nil then { value } else {}
	end
	return words.lines(value)
end

--- Reads a loosely written quest: tasks, tests, changes and lines may be
--- text, and a step without `next` goes on to the one below it. Gives the
--- quest, the problems reading it met, each `{step?, words}`, and what it
--- couldn't read, for a drawing to go on showing: by the list, route or
--- case that would have held it, `{after, text}` each.
function quest.read(given: any)
	local problems = {}
	local unread = {}
	local function keep(where: any, text: any)
		if type(text) == "string" and words.trim(text) ~= "" then
			unread[where] = unread[where] or {}
			table.insert(unread[where], { after = #where, text = words.trim(text) })
		end
	end
	local at = nil
	local function problem(what: string)
		table.insert(problems, { step = at, words = what, stops = true })
	end
	if type(given) ~= "table" then
		problem("Give the quest as an object with a title, a start and its steps")
		given = {}
	end

	-- One thing given as words, or as a table those words read into: a
	-- table is written out and read again, so what comes in is whole.
	local function one(item: any, read: (string) -> any, write: (any) -> string, noun: string)
		if type(item) == "table" then
			local ok, text = pcall(write, item)
			if not ok then
				problem("a " .. noun .. " it can't read: write it as words")
				return nil
			end
			item = text
		end
		local got, why = read(tostring(item or ""))
		if not got then
			problem(why)
		end
		return got
	end
	local function list(value: any, read: (string) -> any, write: (any) -> string, most: number, noun: string)
		local out = {}
		for _, item in items(value) do
			local got = one(item, read, write, noun)
			if got then
				table.insert(out, got)
			else
				keep(out, item)
			end
		end
		if #out > most then
			problem("has " .. #out .. " " .. noun .. "s, and it may have at most " .. most)
		end
		return out
	end
	local function tests(value: any)
		return list(value, words.read_test, words.write_test, 4, "condition")
	end
	local function changes(value: any)
		return list(value, words.read_change, words.write_change, quest.MOST_CHANGES, "change")
	end
	local function task(value: any)
		return one(value, words.read_task, words.write_task, "task")
	end
	local function lines(value: any, who: string?)
		if type(value) == "table" then
			local parts = {}
			for _, item in items(value) do
				if type(item) == "table" then
					if type(item.says) ~= "string" then
						problem("a line needs who says it and what they say")
						continue
					end
					item = words.write_lines({ { who = text_of(item.who) or who or "them", says = item.says } })
				end
				table.insert(parts, tostring(item))
			end
			value = table.concat(parts, "\n")
		end
		local got, why = words.read_lines(value, who)
		if not got then
			problem(why)
			got = {}
			keep(got, value)
		end
		return got
	end

	local title = text_of(given.title)
	if not title then
		problem("Give the quest a title, such as The Miller's Debt")
	end
	local out = {
		format = quest.FORMAT,
		id = quest.id_of(text_of(given.id) or title or "quest"),
		title = title or "Quest",
		about = text_of(given.about),
		together = given.together == true,
		again = if AGAIN[given.again] then given.again else "after_fail",
		hints = given.hints ~= false,
		fails = list(given.fails, quest.read_fail, quest.write_fail, quest.MOST_FAILS, "way to fail"),
		steps = {},
	}
	if given.again ~= nil and not AGAIN[given.again] then
		problem("again is never, after_fail or always")
	end

	local start = if type(given.start) == "table" then given.start else {}
	local who = text_of(start.who)
	local by = text_of(start.by) or (if who then "talk" else "by_itself")
	if not STARTS[by] then
		problem("start.by is talk, near, by_itself or asked, not " .. by)
		by = "talk"
	end
	if (by == "talk" or by == "near") and not who then
		problem(
			if by == "talk" then "Say who gives the quest" else "Say who or what the player comes near to start it"
		)
	end
	-- Only a quest that starts near something has a distance.
	local near = nil
	if by == "near" and type(start.reach) == "number" and start.reach ~= quest.NEAR then
		near = start.reach
		if not (near >= 0.5 and near <= 100) then
			problem("start.reach is a distance from 0.5 to 100")
			near = nil
		end
	end
	out.start = {
		by = by,
		who = who,
		reach = near,
		needs = tests(start.needs),
		offer = lines(start.offer, who),
		yes = other_than(quest.YES, start.yes),
		no = other_than(quest.NO, start.no),
		accepted = lines(start.accepted, who),
		declined = lines(start.declined, who),
		later = lines(start.later, who),
		waiting = lines(start.waiting, who),
	}

	local steps = if type(given.steps) == "table" then given.steps else {}
	if #steps == 0 then
		problem("Give the quest at least one step")
	end
	-- Ids first, so a step may go on to one below it.
	local ids = {}
	local renamed = {}
	for n, step in steps do
		if type(step) == "table" then
			local wanted = text_of(step.id)
			local id = quest.id_of(wanted or text_of(step.title) or ((step.kind or "step") .. "_" .. n), 24)
			local base = id
			local copy = 2
			while ids[id] do
				id = string.sub(base, 1, 21) .. "_" .. copy
				copy += 1
			end
			ids[id] = true
			renamed[n] = id
			if wanted then
				if renamed[wanted] then
					at = id
					problem("two steps are called " .. wanted)
					at = nil
				end
				renamed[wanted] = id
			end
		end
	end
	-- Where a quest goes on to past its last step: an ending it wasn't given.
	local finish = nil
	for n, step in steps do
		if type(step) ~= "table" then
			problem("step " .. n .. " is not an object")
			continue
		end
		at = renamed[n]
		local function to(value: any, optional: boolean?): string?
			local wanted = text_of(value)
			if not wanted then
				if optional then
					return nil
				elseif not renamed[n + 1] and not finish then
					finish = "done"
					while ids[finish] do
						finish ..= "_2"
					end
				end
				return renamed[n + 1] or finish
			end
			if wanted == quest.NOWHERE then
				return nil
			end
			if not renamed[wanted] then
				problem("goes on to " .. wanted .. ", which no step is called")
				return nil
			end
			return renamed[wanted]
		end
		local kind = text_of(step.kind)
			or (if step.options
				then "choice"
				elseif step.routes then "race"
				elseif step.cases then "check"
				elseif step.outcome then "ending"
				elseif step.tasks then "objective"
				elseif step.changes then "change"
				else nil)
		local whole = {
			id = at,
			kind = kind,
			title = text_of(step.title),
			note = text_of(step.note),
		}
		if kind == "objective" then
			whole.tasks = {}
			for _, item in items(step.tasks) do
				local got = task(item)
				if got then
					table.insert(whole.tasks, got)
				else
					keep(whole.tasks, item)
				end
			end
			whole.any = step.any == true
			whole.lines = lines(step.lines, nil)
			whole.seconds = if type(step.seconds) == "number" and step.seconds > 0 then step.seconds else nil
			whole.next = to(step.next)
			whole.late = to(step.late, true)
		elseif kind == "choice" then
			whole.who = text_of(step.who)
			whole.asks = lines(step.asks, whole.who or "them")
			whole.options = {}
			for _, option in items(step.options) do
				if type(option) ~= "table" then
					option = { words = option }
				end
				table.insert(whole.options, {
					words = text_of(option.words) or "",
					reply = lines(option.reply, whole.who or "them"),
					needs = tests(option.needs),
					changes = changes(option.changes),
					next = to(option.next),
				})
			end
		elseif kind == "race" then
			whole.routes = {}
			for _, route in items(step.routes) do
				if type(route) ~= "table" then
					route = { task = route }
				end
				local taken = { task = task(route.task), next = to(route.next) }
				if not taken.task then
					keep(taken, route.task)
				end
				table.insert(whole.routes, taken)
			end
		elseif kind == "check" then
			whole.cases = {}
			for _, case in items(step.cases) do
				if type(case) ~= "table" then
					case = { test = case }
				end
				local got = tests(case.test)
				local looked = { test = got[1], next = to(case.next) }
				if not got[1] then
					keep(looked, case.test)
				end
				table.insert(whole.cases, looked)
			end
			whole.otherwise = to(step.otherwise)
		elseif kind == "change" then
			whole.changes = changes(step.changes)
			whole.next = to(step.next)
		elseif kind == "ending" then
			whole.title = whole.title or "The end"
			whole.outcome = if step.outcome == "failed" then "failed" else "passed"
			whole.says = text_of(step.says)
			whole.lines = lines(step.lines, who)
			whole.changes = changes(step.changes)
		else
			problem("a step's kind is " .. table.concat(quest.KINDS, ", ") .. ', not "' .. tostring(kind) .. '"')
			continue
		end
		table.insert(out.steps, whole)
	end
	at = nil
	if finish then
		table.insert(out.steps, {
			id = finish,
			kind = "ending",
			title = "Done",
			outcome = "passed",
			lines = {},
			changes = {},
		})
	end
	-- In the order a player comes to them, then those nothing leads to by
	-- their ids. Every step names the one after it by now, so a quest reads
	-- the same however its steps were listed or its drawing was saved.
	local number, reached = quest.order(out)
	local others = {}
	for _, step in out.steps do
		if not number[step.id] then
			table.insert(others, step)
		end
	end
	table.sort(others, function(a, b)
		return a.id < b.id
	end)
	out.steps = table.move(others, 1, #others, #reached + 1, reached)
	return out, problems, unread
end

--- A way a whole quest fails, from words: "lose <who or what>", "down"
--- (a player is out of health), "leave <place> beyond <distance>", or a
--- test such as "standing.mara <= -50".
function quest.read_fail(text: string)
	text = words.trim(text)
	local first, rest = string.match(text, "^(%a+)%s*(.*)$")
	first = string.lower(first or "")
	if first == "down" and rest == "" then
		return { fail = "down" }, nil
	elseif first == "lose" and rest ~= "" then
		return { fail = "lose", object = string.gsub(rest, '^"(.*)"$', "%1") }, nil
	elseif first == "leave" then
		local task, why = words.read_task(text)
		if not task then
			return nil, why
		end
		return { fail = "leave", object = task.object, beyond = task.beyond or 30 }, nil
	end
	local test = words.read_test(text)
	if test then
		return { fail = "test", test = test }, nil
	end
	return nil,
		'"' .. text .. '": a quest fails with lose <who or what>, down, leave <place> beyond <distance>, or a test such as standing.mara <= -50'
end

function quest.write_fail(fail): string
	if fail.fail == "lose" then
		return "lose " .. fail.object
	elseif fail.fail == "leave" then
		return words.write_task({ ["do"] = "leave", object = fail.object, beyond = fail.beyond })
	elseif fail.fail == "test" then
		return words.write_test(fail.test)
	end
	return fail.fail
end

-- Walking ----------------------------------------------------------------

--- The step `id` of `q`, or nil.
function quest.step(q, id: string?)
	for _, step in q.steps do
		if step.id == id then
			return step
		end
	end
	return nil
end

--- Every way on from `step`: `{port, next, words}`, where `port` names
--- the way (`next`, `late`, `options.0`, `routes.0`, `cases.0`,
--- `otherwise`) and `words` says what takes it.
function quest.ways(step)
	local out = {}
	local function way(port: string, on: string?, what: string)
		table.insert(out, { port = port, next = on, words = what })
	end
	-- What a task says to do, by the names the quest is written with.
	local function doing(task): string
		return if task
			then words.task_says(task, function(id)
				return id
			end)
			else "Do it"
	end
	if step.kind == "objective" then
		local all = {}
		for _, task in step.tasks do
			table.insert(all, doing(task))
		end
		way("next", step.next, step.title or (if #all > 0 then table.concat(all, if step.any then " or " else " and ") else "Do it"))
		-- With nothing joined there, running out of time fails the quest.
		if step.seconds and step.late then
			way("late", step.late, "Run out of time")
		end
	elseif step.kind == "choice" then
		for n, option in step.options do
			way("options." .. (n - 1), option.next, 'Say "' .. option.words .. '"')
		end
	elseif step.kind == "race" then
		for n, route in step.routes do
			way("routes." .. (n - 1), route.next, doing(route.task))
		end
	elseif step.kind == "check" then
		for n, case in step.cases do
			way("cases." .. (n - 1), case.next, "When " .. (if case.test then words.write_test(case.test) else "it passes"))
		end
		way("otherwise", step.otherwise, "Otherwise")
	elseif step.kind == "change" then
		way("next", step.next, "Go on")
	end
	return out
end

--- Every test in `q`, wherever it is: what it needs to start, what its
--- tasks wait for, what an answer needs, what its checks look at and what
--- fails it.
function quest.tests(q)
	local out = {}
	local function add(tests)
		for _, test in tests or {} do
			table.insert(out, test)
		end
	end
	add(q.start.needs)
	for _, step in q.steps do
		for _, task in step.tasks or {} do
			add({ task.test })
		end
		for _, option in step.options or {} do
			add(option.needs)
		end
		for _, route in step.routes or {} do
			add({ route.task and route.task.test })
		end
		for _, case in step.cases or {} do
			add({ case.test })
		end
	end
	for _, fail in q.fails do
		add({ fail.test })
	end
	return out
end

--- Every change `q` makes, wherever it is.
function quest.changes(q)
	local out = {}
	for _, step in q.steps do
		for _, change in step.changes or {} do
			table.insert(out, change)
		end
		for _, option in step.options or {} do
			for _, change in option.changes do
				table.insert(out, change)
			end
		end
	end
	return out
end

--- Everyone whose feelings about the player `q` changes or looks at: the
--- names after `standing.` in it.
function quest.standings(q): { [string]: boolean }
	local out = {}
	for _, list in { quest.changes(q), quest.tests(q) } do
		for _, one in list do
			if one.group == "standing" and not one.of then
				out[one.name] = true
			end
		end
	end
	return out
end

--- How people take an answer that makes `changes`, for the player to see:
--- `{who, words}` each, `who` being the name after `standing.`. None when
--- the quest keeps it to itself.
function quest.felt(q, changes)
	local out = {}
	for _, change in if q.hints then changes else {} do
		if change.group == "standing" and not change.of and change.op == "+" and change.value ~= 0 then
			table.insert(out, { who = change.name, words = if change.value > 0 then "likes that." else "doesn't like that." })
		end
	end
	return out
end

--- The steps the quest can reach, in the order a player first could,
--- which is also the number each has: {[id] = number} and the list.
function quest.order(q)
	local number = {}
	local list = {}
	local first = q.steps[1]
	local queue = if first then { first.id } else {}
	local head = 1
	while queue[head] do
		local id = queue[head]
		head += 1
		if not number[id] then
			local step = quest.step(q, id)
			if step then
				table.insert(list, step)
				number[id] = #list
				for _, way in quest.ways(step) do
					if way.next then
						table.insert(queue, way.next)
					end
				end
			end
		end
	end
	return number, list
end

--- Every ending a player can reach, with the shortest way there: a list
--- of `{ending, way = { {step, words} }}`.
function quest.endings(q)
	local from = {}
	local first = q.steps[1]
	local queue = if first then { first.id } else {}
	local seen = {}
	if first then
		seen[first.id] = true
	end
	local out = {}
	local head = 1
	while queue[head] do
		local step = quest.step(q, queue[head])
		head += 1
		if not step then
			continue
		end
		if step.kind == "ending" then
			local way = {}
			local id = step.id
			while from[id] do
				table.insert(way, 1, { step = from[id].step, words = from[id].words })
				id = from[id].step
			end
			table.insert(out, { ending = step, way = way })
		end
		for _, on in quest.ways(step) do
			if on.next and not seen[on.next] then
				seen[on.next] = true
				from[on.next] = { step = step.id, words = on.words }
				table.insert(queue, on.next)
			end
		end
	end
	return out
end

--- Which steps can come round again: those a way on from leads back to.
function quest.loops(q): { [string]: boolean }
	local out = {}
	for _, step in q.steps do
		local seen = {}
		local queue = {}
		for _, way in quest.ways(step) do
			table.insert(queue, way.next)
		end
		while #queue > 0 do
			local id = table.remove(queue)
			if id and not seen[id] then
				seen[id] = true
				local on = quest.step(q, id)
				if on then
					for _, way in quest.ways(on) do
						if way.next then
							table.insert(queue, way.next)
						end
					end
				end
			end
		end
		out[step.id] = seen[step.id] == true
	end
	return out
end

--- `lines` as the talks they make, in order: `{who, lines}`, each with
--- whoever of `people` speaks first in it. Lines of anyone else, such as
--- the player, belong to the talk they fall in; `people` left out, every
--- speaker has a talk of their own.
function quest.talks(lines, people: { [string]: boolean }?)
	local out = {}
	local by = {}
	local before = {}
	local now = nil
	for _, line in lines do
		if not people or people[line.who] then
			now = by[line.who]
			if not now then
				now = { who = line.who, lines = before }
				before = {}
				by[line.who] = now
				table.insert(out, now)
			end
		end
		table.insert(if now then now.lines else before, line)
	end
	return out
end

--- What is said as the player does the talk task `n` of `step`: the whole
--- of its lines when it is the step's only talk.
function quest.said_at(step, n: number)
	local people = {}
	for _, task in step.tasks do
		if task["do"] == "talk" then
			people[task.object] = true
		end
	end
	local who = step.tasks[n].object
	for _, talk in quest.talks(step.lines, people) do
		if talk.who == who then
			return talk.lines
		end
	end
	return {}
end

-- Checking ---------------------------------------------------------------

--- What would stop the quest working, or leave a player stuck: a list of
--- `{step?, words, stops}`, where `stops` is false for a word of advice.
function quest.check(q)
	local out = {}
	local function say(step, what: string, advice: boolean?)
		table.insert(out, { step = step and step.id, words = what, stops = not advice })
	end
	local first = q.steps[1]
	if not first then
		say(nil, "The quest has no steps yet")
		return out
	end
	if #q.steps > quest.MOST_STEPS then
		say(nil, "The quest has " .. #q.steps .. " steps, and it may have at most " .. quest.MOST_STEPS .. ". Split it into two, the second needing the first done")
	end
	local number = quest.order(q)
	local loops = quest.loops(q)
	local notes = 0
	-- Which steps an ending can be reached from.
	local ends = {}
	local changed = true
	for _, step in q.steps do
		ends[step.id] = step.kind == "ending"
	end
	while changed do
		changed = false
		for _, step in q.steps do
			if not ends[step.id] then
				for _, way in quest.ways(step) do
					if way.next and ends[way.next] then
						ends[step.id] = true
						changed = true
						break
					end
				end
			end
		end
	end
	local titles = {}
	for _, step in q.steps do
		if not number[step.id] then
			say(step, "Nothing leads here, so no player would see it", true)
			continue
		end
		for _, way in quest.ways(step) do
			if not way.next then
				say(step, 'Nothing follows "' .. way.words .. '": join it to a step')
			end
		end
		if step.kind ~= "ending" and not ends[step.id] then
			say(step, "No ending can be reached from here")
		end
		if step.note then
			notes += 1
			if loops[step.id] then
				say(step, "The quest can come back here, so its journal note shows only while the player is on it", true)
			end
		end
		if step.kind == "objective" then
			if #step.tasks == 0 then
				say(step, "Give it at least one task, such as reach dock")
			elseif #step.tasks > quest.MOST_TASKS then
				say(step, "It has " .. #step.tasks .. " tasks, and it may have at most " .. quest.MOST_TASKS)
			end
			if step.late and not step.seconds then
				say(step, "Too late is joined, so give it a time limit in seconds")
			end
			local talked = {}
			for _, task in step.tasks do
				if task["do"] == "talk" then
					if talked[task.object] then
						say(step, "It talks to " .. task.object .. " twice: once is enough")
					end
					talked[task.object] = true
				end
			end
		elseif step.kind == "choice" then
			if not step.who then
				say(step, "Say who the player talks to")
			end
			if #step.options < 2 then
				say(step, "Give the player at least two answers")
			elseif #step.options > quest.MOST_BRANCHES then
				say(step, "It has " .. #step.options .. " answers, and it may have at most " .. quest.MOST_BRANCHES)
			end
			local free = #step.options == 0
			for n, option in step.options do
				if option.words == "" then
					say(step, "Answer " .. n .. " has no words")
				end
				if #option.needs == 0 then
					free = true
				end
			end
			if not free then
				say(step, "Every answer has a condition, so a player who meets none is stuck: give one of them none")
			end
		elseif step.kind == "race" then
			if #step.routes < 2 then
				say(step, "Give it at least two things that could happen first")
			elseif #step.routes > quest.MOST_BRANCHES then
				say(step, "It has " .. #step.routes .. " things, and it may have at most " .. quest.MOST_BRANCHES)
			end
			for _, route in step.routes do
				if route.task and route.task["do"] == "talk" then
					say(step, "Talking can't race here: give the player a choice instead")
				end
			end
		elseif step.kind == "check" then
			if #step.cases == 0 then
				say(step, "Give it something to check, such as standing.mara >= 10")
			elseif #step.cases > quest.MOST_BRANCHES then
				say(step, "It has " .. #step.cases .. " checks, and it may have at most " .. quest.MOST_BRANCHES)
			end
			for n, case in step.cases do
				if not case.test then
					say(step, "Check " .. n .. " has nothing to check")
				end
			end
		elseif step.kind == "change" then
			if #step.changes == 0 and not step.note then
				say(step, "It changes nothing: give it a change, such as standing.mara +10, or a journal note")
			end
		elseif step.kind == "ending" then
			if titles[step.title] then
				say(step, "Another ending is called " .. step.title .. " too: give each its own name", true)
			end
			titles[step.title] = true
		end
	end
	if notes > quest.MOST_NOTES then
		say(nil, "It has " .. notes .. " journal notes, and it may have at most " .. quest.MOST_NOTES)
	end
	-- Steps with nothing to wait for that come back round to themselves.
	local function runs_on(step): boolean
		return step ~= nil and (step.kind == "change" or step.kind == "check")
	end
	for _, step in q.steps do
		local seen = {}
		local queue = if runs_on(step) then { step } else {}
		while #queue > 0 and not seen[step.id] do
			for _, way in quest.ways(table.remove(queue)) do
				local on = quest.step(q, way.next)
				if runs_on(on) and not seen[on.id] then
					seen[on.id] = true
					table.insert(queue, on)
				end
			end
		end
		if seen[step.id] then
			say(step, "The quest could go round and round here with nothing for the player to do")
		end
	end
	return out
end

return quest
