-- How a quest plays, with nothing but plain tables: the small state
-- machine every engine's version of the kit has to match. The Studio uses
-- it to try a quest before the game plays it, and `core/quest.test.json`
-- is a play written down, which a version for another engine must repeat.
--
-- A run is `{ state = "open" | "taken" | "done" | "failed", step?, ending?,
-- done = {[n] = true}, notes = {step ids}, values = {["group.name"] =
-- value}, quests = {[id] = {state, ending?}}, said = {what happened} }`,
-- each thing said being `{kind, who?, words}`: a `line` someone says, how
-- someone `felt` about an answer, a journal `note`, a `change` and an `end`.
-- `play.act(q, run, act)` takes what a player did: `start`, `task.<n>`,
-- `answer.<n>`, `route.<n>`, `late` or `fail.<n>`, each `n` from 1.

local quest = require("./quest")
local words = require("./words")

local play = {}

--- A new run of `q`, not yet taken. `values` are what its tests would
--- read before it starts, by "group.name".
function play.new(values: { [string]: any }?)
	return {
		state = "open",
		done = {},
		notes = {},
		values = table.clone(values or {}),
		quests = {},
		said = {},
	}
end

--- The name of a test's or a change's value among a run's `values`.
function play.key(one): string
	return (if one.of then one.of .. "." else "") .. one.group .. "." .. one.name
end

local function read(run, q)
	return function(test)
		if test.quest then
			if test.quest == q.id then
				return { state = run.state, ending = run.ending }
			end
			return run.quests[test.quest]
		end
		return run.values[play.key(test)]
	end
end

--- Whether every one of `tests` passes in this run.
function play.passes(q, run, tests): boolean
	for _, test in tests or {} do
		if not words.passes(test, read(run, q)) then
			return false
		end
	end
	return true
end

local function say(run, kind: string, what: string, who: string?)
	table.insert(run.said, { kind = kind, who = who, words = what })
end

local function lines(run, said)
	for _, line in said do
		say(run, "line", line.says, line.who)
	end
end

-- Adds `by` to the value `key`. How someone feels stays between -100 and
-- 100, and nobody carries fewer than none of an item.
local function add(run, group: string, key: string, by: number)
	local now = run.values[key]
	local value = (if type(now) == "number" then now else 0) + by
	if group == "standing" then
		value = math.clamp(value, -100, 100)
	elseif group == "pack" then
		value = math.max(value, 0)
	end
	run.values[key] = value
end

local function change(run, changes)
	for _, one in changes or {} do
		local key = play.key(one)
		if one.op == "=" then
			run.values[key] = one.value
		else
			add(run, one.group, key, one.value)
		end
		say(run, "change", words.write_change(one))
	end
end

local function failed(run, what: string)
	run.state = "failed"
	run.ending = nil
	say(run, "end", what)
end

-- Fails the quest when one of the values that fail it is so by now, which
-- is looked at after everything that may change one and before anything
-- else happens. Gives whether it did.
local function lost(q, run): boolean
	for _, fail in q.fails do
		if fail.test and play.passes(q, run, { fail.test }) then
			failed(run, "The quest failed")
			return true
		end
	end
	return false
end

-- What doing `task` leaves so: what the player collected is carried, what
-- they delivered is handed over, and what the task waited for has come.
local function did(run, q, task)
	local kind = task["do"]
	if kind == "collect" or kind == "deliver" then
		local key = "pack." .. quest.id_of(task.item, 64)
		local count = task.count or 1
		local now = run.values[key]
		now = math.max(if type(now) == "number" then now else 0, count)
		run.values[key] = if kind == "deliver" then now - count else now
	elseif kind == "until" and not play.passes(q, run, { task.test }) then
		local test = task.test
		if not test.quest then
			run.values[play.key(test)] = test.value
		elseif test.quest ~= q.id then
			run.quests[test.quest] = if test.is == "ended"
				then { state = "done", ending = test.ending }
				else { state = test.is }
		end
	end
end

-- Goes to the step `id`, through every step with nothing to wait for.
local function go(q, run, id: string?)
	for _ = 1, 2 * #q.steps + 1 do
		local step = quest.step(q, id)
		if not step then
			error("nothing follows here", 0)
		end
		run.step = step.id
		run.done = {}
		if step.note and not table.find(run.notes, step.id) then
			table.insert(run.notes, step.id)
			say(run, "note", step.note)
		end
		if step.kind == "change" then
			change(run, step.changes)
		end
		if step.kind ~= "ending" and lost(q, run) then
			return
		elseif step.kind == "change" then
			id = step.next
		elseif step.kind == "check" then
			id = step.otherwise
			for _, case in step.cases do
				if case.test and play.passes(q, run, { case.test }) then
					id = case.next
					break
				end
			end
		elseif step.kind == "ending" then
			run.state = if step.outcome == "failed" then "failed" else "done"
			run.ending = step.id
			change(run, step.changes)
			say(run, "end", step.says or step.title)
			lines(run, step.lines)
			return
		else
			if step.kind == "choice" then
				lines(run, step.asks)
			end
			return
		end
	end
	error("the quest goes round and round with nothing to do", 0)
end

--- What a player could do now: `{act, words, open}`, `open` false when a
--- condition keeps it from them. `called(id)` gives the name people see
--- for an object.
function play.acts(q, run, called: ((string) -> string)?)
	local out = {}
	local function act(id: string, what: string, open: boolean?)
		table.insert(out, { act = id, words = what, open = open ~= false })
	end
	called = called or function(id: string): string
		return id
	end
	if run.state == "open" then
		local yes = if q.start.by == "talk" then q.start.yes or quest.YES else "Take the quest"
		act("start", yes, play.passes(q, run, q.start.needs))
		return out
	elseif run.state ~= "taken" then
		return out
	end
	local step = quest.step(q, run.step)
	if step.kind == "objective" then
		for n, task in step.tasks do
			if not run.done[n] then
				act("task." .. n, words.task_says(task, called))
			end
		end
		if step.seconds then
			act("late", "Run out of time")
		end
	elseif step.kind == "choice" then
		for n, option in step.options do
			act("answer." .. n, option.words, play.passes(q, run, option.needs))
		end
	elseif step.kind == "race" then
		for n, route in step.routes do
			act("route." .. n, words.task_says(route.task, called))
		end
	end
	for n, fail in q.fails do
		act("fail." .. n, "Fail: " .. quest.write_fail(fail))
	end
	return out
end

--- Does `act` in `run`, which it changes. An act the player can't do now
--- stops with why.
function play.act(q, run, act: string)
	local open = nil
	for _, one in play.acts(q, run) do
		if one.act == act then
			open = one.open
		end
	end
	if open == nil then
		error(act .. " can't be done now", 0)
	elseif not open then
		error(act .. " needs a condition that isn't met", 0)
	end
	run.said = {}
	local kind, n = string.match(act, "^(%a+)%.?(%d*)$")
	n = tonumber(n) or 1
	if kind == "start" then
		run.state = "taken"
		lines(run, q.start.accepted)
		go(q, run, q.steps[1].id)
		return
	end
	if kind == "fail" then
		failed(run, "The quest failed")
		return
	end
	local step = quest.step(q, run.step)
	if kind == "task" then
		run.done[n] = true
		if step.tasks[n]["do"] == "talk" then
			lines(run, quest.said_at(step, n))
		end
		did(run, q, step.tasks[n])
		if lost(q, run) then
			return
		end
		local all = true
		for m in step.tasks do
			all = all and run.done[m] == true
		end
		if all or step.any then
			go(q, run, step.next)
		end
	elseif kind == "late" then
		if step.late then
			go(q, run, step.late)
		else
			failed(run, "Too late: the quest failed")
		end
	elseif kind == "answer" then
		local option = step.options[n]
		lines(run, option.reply)
		for _, felt in quest.felt(q, option.changes) do
			say(run, "felt", felt.words, felt.who)
		end
		change(run, option.changes)
		if not lost(q, run) then
			go(q, run, option.next)
		end
	else
		did(run, q, step.routes[n].task)
		if not lost(q, run) then
			go(q, run, step.routes[n].next)
		end
	end
end

--- Plays the way `acts` go and gives the run, for a saved test.
function play.through(q, acts: { string }, values: { [string]: any }?)
	local run = play.new(values)
	for _, act in acts do
		play.act(q, run, act)
	end
	return run
end

return play
