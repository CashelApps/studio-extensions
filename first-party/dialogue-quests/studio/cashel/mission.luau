-- A quest as one of the game's missions: each of its steps becomes a step
-- of the mission, which keeps the player's progress as it goes.

local progress = require("./progress")
local quest = require("../core/quest")
local words = require("../core/words")

local mission = {}

--- The most steps one of the game's missions may have.
mission.MOST_STEPS = 64

local MOST_SAYS = 200
local MOST_TITLE = 80
local MOST_CREW = 8
-- The most of one item a step hands out or takes.
local MOST_GIVEN = 100000

local function cut(text: string, most: number): string
	local length = utf8.len(text)
	if length and length <= most then
		return text
	end
	return string.sub(text, 1, utf8.offset(text, most) - 1) .. "…"
end

--- A task as a goal, or nil and why. A talk is something the player says,
--- which `told` holds.
local function goal_of(task, told: number, ctx)
	local kind = task["do"]
	local function where()
		return ctx.object(task.object)
	end
	if kind == "talk" then
		local who, why = where()
		if not who then
			return nil, why
		end
		return {
			goal = "state",
			object = "crew",
			component = progress.TALK,
			field = progress.TOLD,
			equals = told,
		}, nil, who
	elseif kind == "until" then
		return progress.goal(task.test, ctx)
	elseif kind == "survive" then
		return { goal = "survive", seconds = task.seconds }, nil
	elseif kind == "collect" then
		local item, why = ctx.item(task.item)
		if not item then
			return nil, why
		end
		return { goal = "collect", item = item, count = task.count or 1 }, nil
	end
	local object, why = where()
	if not object then
		return nil, why
	end
	if kind == "reach" then
		return { goal = "reach", object = object, within = task.within or 3 }, nil
	elseif kind == "stay" then
		return { goal = "stay", object = object, within = task.within or 3, seconds = task.seconds }, nil
	elseif kind == "deliver" then
		local item, missing = ctx.item(task.item)
		if not item then
			return nil, missing
		end
		return {
			goal = "deliver",
			item = item,
			count = task.count or 1,
			object = object,
			within = task.within or 3,
		},
			nil
	elseif kind == "defeat" then
		return { goal = "removed", object = object }, nil
	elseif kind == "defend" then
		return { goal = "defend", object = object, seconds = task.seconds }, nil
	elseif kind == "ride" then
		return { goal = "ride", object = object }, nil
	end
	return { goal = "escape", object = object, beyond = task.beyond or 30 }, nil
end

--- The mission of `entry` (a quest with its layout), and what would stop
--- it working: `{step?, words, stops}` each. With `from` it begins part of
--- the way through, for a look at it on a copy of the game: `{step, done,
--- log, gives}`, the step it goes on at, which of that step's tasks are
--- done, the log up to it and what the player has in hand by then.
function mission.of(entry, ctx, from)
	local q = entry.quest
	local lay = entry.layout
	local problems = {}
	local at = nil
	local function problem(what: string?)
		table.insert(problems, { step = at, words = what or "it can't be built", stops = true })
	end
	local function set(component: string, field: string, value: any)
		return { object = "crew", component = component, field = field, set = value }
	end
	local function noted(bit: number)
		return { object = "crew", component = progress.LOG, field = q.id, add = 2 ^ bit }
	end
	local function forget()
		return set(progress.TALK, progress.TOLD, 0)
	end
	--- Has the mission's step `step` hand out `give`, with whatever it hands
	--- out of the same item already: a step names each item once.
	local function hand(step, give)
		local gives = step.gives or {}
		local count = give.count or 1
		for n, one in gives do
			if one.item == give.item then
				count += one.count or 1
				table.remove(gives, n)
				break
			end
		end
		if math.abs(count) > MOST_GIVEN then
			problem("it hands out at most " .. MOST_GIVEN .. " of one item at a time")
		elseif count ~= 0 then
			table.insert(gives, { item = give.item, count = if count ~= 1 then count else nil })
		end
		step.gives = if #gives > 0 then gives else nil
	end
	--- Puts what `changes` do on the mission's step `step`.
	local function change(step, changes)
		for _, one in changes do
			local effect, give, why = progress.change(one, ctx)
			if effect then
				table.insert(step.on_start, effect)
			elseif give then
				hand(step, give)
			else
				problem(why)
			end
		end
	end
	local function called(id: string): string
		return ctx.called(id)
	end

	local steps = {}
	local first = lay.steps[1]
	local begin: any = { id = "begin__1", says = cut(q.title, MOST_SAYS), on_start = {}, ["then"] = first and first.id }
	if from then
		begin["then"] = from.step
		for _, give in from.gives do
			hand(begin, give)
		end
	end
	if lay.bits > 0 then
		table.insert(begin.on_start, set(progress.LOG, q.id, if from then from.log else 0))
	end
	if lay.talks then
		table.insert(begin.on_start, forget())
	end
	if #begin.on_start > 0 or from then
		table.insert(steps, begin)
	end

	for n, step in lay.steps do
		at = step.id
		-- Where it goes on from: what is done there already isn't asked again.
		local here = from ~= nil and from.step == step.id
		local out: any = {
			id = step.id,
			says = cut(q.title, MOST_SAYS),
			on_start = { set(progress.STAGE, q.id, n) },
		}
		if lay.notes[step.id] then
			table.insert(out.on_start, noted(lay.notes[step.id]))
		end
		-- Coming back to a step, what was said the last time is over.
		local function fresh()
			if lay.loops[step.id] then
				table.insert(out.on_start, forget())
			end
		end
		table.insert(steps, out)
		if step.kind == "objective" then
			out.goals = {}
			local told = {}
			local only_talks = true
			for k, task in step.tasks do
				if here and from.done[k] then
					continue
				end
				local goal, why, who = goal_of(task, progress.told(lay, step.id, k), ctx)
				if goal then
					goal.says = cut(words.task_says(task, called), MOST_SAYS)
					table.insert(told, goal.says)
					table.insert(out.goals, goal)
				else
					problem(why)
				end
				if who then
					out.marker = out.marker or who
					fresh()
				else
					only_talks = false
				end
			end
			-- A goal with a place of its own is marked there once the talk
			-- beside it isn't all there is to do.
			if not only_talks then
				out.marker = nil
			end
			if step.any and #out.goals > 1 then
				out.needs = "any"
			end
			out.says = cut(step.title or table.concat(told, ", "), MOST_SAYS)
			out.seconds = step.seconds
			out.late = step.late
			out["then"] = step.next
		elseif step.kind == "choice" then
			local who, why = ctx.object(step.who or "")
			if not who then
				problem(why)
			end
			fresh()
			out.says = cut(step.title or ("Talk to " .. called(step.who or "")), MOST_SAYS)
			out.marker = who
			out.needs = "any"
			out.goals = {}
			for k, option in step.options do
				local id = step.id .. "__" .. k
				table.insert(out.goals, {
					goal = "state",
					object = "crew",
					component = progress.TALK,
					field = progress.TOLD,
					equals = progress.told(lay, step.id, k),
					["then"] = id,
				})
				local after: any = { id = id, says = out.says, on_start = {}, ["then"] = option.next }
				if lay.answers[step.id] then
					table.insert(after.on_start, noted(lay.answers[step.id] + k - 1))
				end
				change(after, option.changes)
				table.insert(steps, after)
			end
		elseif step.kind == "race" then
			out.needs = "any"
			out.goals = {}
			local told = {}
			for _, route in step.routes do
				if route.task then
					local goal, why = goal_of(route.task, 0, ctx)
					if goal then
						goal.says = cut(words.task_says(route.task, called), MOST_SAYS)
						goal["then"] = route.next
						table.insert(told, goal.says)
						table.insert(out.goals, goal)
					else
						problem(why)
					end
				end
			end
			out.says = cut(step.title or table.concat(told, " or "), MOST_SAYS)
		elseif step.kind == "check" then
			out.needs = "any"
			out.goals = {}
			for _, case in step.cases do
				if case.test then
					local goal, why = progress.goal(case.test, ctx)
					if goal then
						goal["then"] = case.next
						table.insert(out.goals, goal)
					else
						problem(why)
					end
				end
			end
			-- Looked at once: with none of them so, it goes on otherwise.
			out.seconds = 0.01
			out.late = step.otherwise
		elseif step.kind == "change" then
			change(out, step.changes)
			out["then"] = step.next
		elseif step.kind == "ending" then
			out.on_start = { set(progress.STAGE, q.id, progress.at_ending(lay, step)) }
			if not here then
				change(out, step.changes)
			end
			out.says = cut(step.title, MOST_SAYS)
			out.ends = step.outcome
		end
	end
	at = nil

	local fails = {}
	for _, fail in q.fails do
		if fail.fail == "down" then
			table.insert(fails, { fail = "down" })
		elseif fail.fail == "test" then
			local goal, why = progress.goal(fail.test, ctx)
			if goal and goal.goal == "state" then
				goal.goal = nil
				goal.fail = "state"
				table.insert(fails, goal)
			else
				problem(why or (words.write_test(fail.test) .. ": a quest can't fail by what a player carries"))
			end
		else
			local object, why = ctx.object(fail.object)
			if not object then
				problem(why)
			elseif fail.fail == "lose" then
				table.insert(fails, { fail = "destroyed", object = object })
			else
				table.insert(fails, { fail = "left", object = object, beyond = fail.beyond })
			end
		end
	end

	if #steps > mission.MOST_STEPS then
		table.insert(problems, {
			words = "The quest makes "
				.. #steps
				.. " steps for the game with its answers counted, and it may have at most "
				.. mission.MOST_STEPS
				.. ": split it into two quests",
			stops = true,
		})
	end
	if lay.bits > progress.MOST_BITS then
		table.insert(problems, {
			words = "The quest has "
				.. lay.bits
				.. " journal notes and answers together, and it may have at most "
				.. progress.MOST_BITS
				.. ": split it into two quests",
			stops = true,
		})
	end

	local definition: any = {
		title = cut(q.title, MOST_TITLE),
		says = if q.about then cut(q.about, MOST_SAYS) else nil,
		steps = steps,
		-- The Quest part says who may take it again.
		again = "always",
		-- An ending has said its own number: this is for failing on the way.
		on_fail = {
			{ object = "crew", component = progress.STAGE, field = q.id, at_least = progress.FAILED },
		},
	}
	if #fails > 0 then
		definition.fails = fails
	end
	if q.together then
		definition.crew = { min = 1, max = MOST_CREW, reach = 0 }
	end
	return definition, problems
end

return mission
