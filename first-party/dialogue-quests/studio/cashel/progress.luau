-- Where a quest's progress lives in a Cashel game, and how a quest's
-- tests and changes read there.
--
-- Every player carries:
-- - `quests`, a whole number for each quest: 0 not taken, 1 to 99 the step
--   they are at, 100 and up done (100 plus the ending's number), 200 and
--   up failed (200 alone when it failed on the way to an ending);
-- - `quest_log`, a whole number for each quest whose bits say which journal
--   notes the player has and which answers they gave;
-- - `quest_talk.told`, the last thing they said in a quest, a number no
--   other answer or talk has.
-- `standing` and `facts`, which the kit adds as quests use them, say how
-- characters feel about the player and what they have done.

local quest = require("../core/quest")
local words = require("../core/words")

local progress = {}

progress.STAGE = "quests"
progress.LOG = "quest_log"
progress.TALK = "quest_talk"
progress.TOLD = "told"

--- What a quest's number reads once it is done, and once it failed.
progress.DONE = 100
progress.FAILED = 200
progress.MOST_STAGE = 299

--- The most notes and answers one quest keeps: a whole number holds as
--- many yes-or-noes without losing one.
progress.MOST_BITS = 48

--- The most quests one game has: every player carries two values for each,
--- of the 128 an object may.
progress.MOST_QUESTS = 40

--- The most one character's standing may be, either way.
progress.MOST_STANDING = 100

--- The groups of values the kit adds to the player as quests use them.
progress.OWN = {
	standing = {
		label = "Standing",
		kind = "int",
		field = function(label: string)
			return {
				label = label,
				kind = { kind = "int", min = -progress.MOST_STANDING, max = progress.MOST_STANDING },
				default = { int = 0 },
			}
		end,
	},
	facts = {
		label = "Facts",
		kind = "bool",
		field = function(label: string)
			return { label = label, kind = { kind = "bool" }, default = { bool = false } }
		end,
	},
}

--- Numbers everything of `q` that the player's progress names: its steps
--- in the order a player could come to them, its endings, and a bit for
--- each journal note and each answer. A step the quest can come back to
--- has no bits, as they are set once.
function progress.layout(q, number: number)
	local order, list = quest.order(q)
	local out = {
		number = number,
		order = order,
		steps = list,
		loops = quest.loops(q),
		notes = {},
		answers = {},
		endings = {},
		bits = 0,
		talks = false,
	}
	local ending = 0
	for _, step in list do
		if step.note and not out.loops[step.id] then
			out.notes[step.id] = out.bits
			out.bits += 1
		end
		if step.kind == "choice" then
			out.talks = true
			if not out.loops[step.id] then
				out.answers[step.id] = out.bits
				out.bits += #step.options
			end
		elseif step.kind == "objective" then
			for _, task in step.tasks do
				out.talks = out.talks or task["do"] == "talk"
			end
		elseif step.kind == "ending" then
			ending += 1
			out.endings[step.id] = ending
		end
	end
	return out
end

--- The number the player's `told` reads once they gave answer, or did
--- talk task, `n` (from 1) of the step `id`.
function progress.told(lay, id: string, n: number): number
	return lay.number * 1000 + lay.order[id] * 10 + n
end

--- What the quest's number reads at its ending `step`.
function progress.at_ending(lay, step): number
	local base = if step.outcome == "failed" then progress.FAILED else progress.DONE
	return base + lay.endings[step.id]
end

-- Where a player stands --------------------------------------------------

-- What a quest of the kit's first version keeps, by how it stands.
local OLD = { open = 0, taken = 1, done = 2, failed = 3 }

--- What a player carries while the quest `id` stands as `run` says, a
--- `{state, step?, ending?}` with the ids of its steps: the component, the
--- field and its number. Nil when the game has no such quest.
function progress.at(id: string, run, ctx): (string?, string?, number?)
	local entry = ctx.quests[id]
	if not entry then
		if ctx.old[id] then
			return "quest_" .. id, "status", OLD[run.state]
		end
		return nil, nil, nil
	end
	local lay = entry.layout
	local number = 0
	if run.state == "taken" then
		number = lay.order[run.step] or 1
	elseif run.state ~= "open" then
		local ending = run.ending and quest.step(entry.quest, run.ending)
		if ending and lay.endings[ending.id] then
			number = progress.at_ending(lay, ending)
		else
			number = if run.state == "failed" then progress.FAILED else progress.DONE
		end
	end
	return progress.STAGE, entry.id, number
end

--- The quest's log once the player has the notes of the steps `notes` and
--- gave the answers `answers`, a number by the step that asked.
function progress.log(lay, notes: { string }, answers: { [string]: number }): number
	local log = 0
	for _, id in notes do
		local bit = lay.notes[id]
		log += if bit then 2 ^ bit else 0
	end
	for id, n in answers do
		local first = lay.answers[id]
		log += if first then 2 ^ (first + n - 1) else 0
	end
	return log
end

-- Tests ------------------------------------------------------------------

--- Where a test of another quest looks: the state, the field and the
--- lowest and highest it may read; or nil and why it can't be tested.
--- `ctx.quests` holds the game's quests by id, and `ctx.old` those the
--- kit's first version made, which keep a state each.
local function stands(test, ctx)
	local entry = ctx.quests[test.quest]
	if not entry then
		if ctx.old[test.quest] and test.is ~= "ended" then
			local value = OLD[test.is]
			return { "quest_" .. test.quest, "status", value, value }, nil
		end
		return nil, "the game has no quest called " .. test.quest .. " yet: build that one first"
	end
	local low, high = 0, 0
	if test.is == "taken" then
		low, high = 1, progress.DONE - 1
	elseif test.is == "done" then
		low, high = progress.DONE, progress.FAILED - 1
	elseif test.is == "failed" then
		low, high = progress.FAILED, progress.MOST_STAGE
	elseif test.is == "ended" then
		local ending = quest.step(entry.quest, test.ending)
		if not ending or ending.kind ~= "ending" or not entry.layout.endings[ending.id] then
			local names = {}
			for _, step in entry.layout.steps do
				if step.kind == "ending" then
					table.insert(names, step.id)
				end
			end
			return nil,
				"quest " .. test.quest .. " has no ending called " .. tostring(test.ending) .. ": its endings are " .. table.concat(names, ", ")
		end
		low = progress.at_ending(entry.layout, ending)
		high = low
	end
	return { progress.STAGE, entry.id, low, high }, nil
end

--- Checks that the value a test or a change names is there and is what it
--- is compared with: its kind, or nil and why.
local function kind_of(one, ctx): (string?, string?)
	local kind, why = ctx.value(one)
	if not kind then
		return nil, why
	end
	local path = (if one.of then one.of .. "." else "") .. one.group .. "." .. one.name
	local yes = type(one.value) == "boolean"
	if yes ~= (kind == "bool") then
		return nil,
			if yes
				then path .. " is a number, not yes or no"
				else path .. " is yes or no: write " .. path .. " = yes"
	end
	return kind, nil
end

local function as_number(value: any): number
	if type(value) == "boolean" then
		return if value then 1 else 0
	end
	return value
end

--- A test as one of a mission's goals, or nil and why.
function progress.goal(test, ctx)
	if test.quest then
		local at, why = stands(test, ctx)
		if not at then
			return nil, why
		end
		local goal: any = { goal = "state", object = "crew", component = at[1], field = at[2] }
		if at[3] == at[4] then
			goal.equals = at[3]
		else
			goal.at_least = at[3]
			goal.at_most = at[4]
		end
		return goal, nil
	elseif test.group == "pack" then
		local item, why = ctx.item(test.name)
		if not item then
			return nil, why
		elseif test.op ~= ">=" or type(test.value) ~= "number" or test.value < 1 then
			return nil,
				"what a player carries is checked with >= and a count from 1, such as pack."
					.. test.name
					.. " >= 3: put that way on first, and what follows without it under otherwise"
		end
		return { goal = "collect", item = item, count = test.value }, nil
	end
	local _, why = kind_of(test, ctx)
	if why then
		return nil, why
	end
	local object, missing = "crew", nil
	if test.of then
		object, missing = ctx.object(test.of)
		if not object then
			return nil, missing
		end
	end
	local goal: any = { goal = "state", object = object, component = test.group, field = test.name }
	goal[if test.op == ">=" then "at_least" elseif test.op == "<=" then "at_most" else "equals"] = as_number(test.value)
	return goal, nil
end

--- A test as a condition in a story, or nil and why.
function progress.condition(test, ctx): (string?, string?)
	if test.quest then
		local at, why = stands(test, ctx)
		if not at then
			return nil, why
		end
		local name = "$" .. at[1] .. "_" .. at[2]
		if at[3] == at[4] then
			return name .. " == " .. at[3], nil
		end
		return "(" .. name .. " >= " .. at[3] .. " and " .. name .. " <= " .. at[4] .. ")", nil
	elseif test.group == "pack" or test.of then
		return nil,
			words.write_test(test)
				.. ": a talk only knows the player's own values and quests, so check this on a step of its own before the talk"
	end
	local _, why = kind_of(test, ctx)
	if why then
		return nil, why
	end
	local op = if test.op == "=" then "==" else test.op
	local value = if type(test.value) == "boolean" then tostring(test.value) else words.number(test.value)
	return "$" .. test.group .. "_" .. test.name .. " " .. op .. " " .. value, nil
end

--- A test as the plain words the kit's Quest part reads as the game
--- plays: `<state>.<field> <op> <number>`, several with "; " between.
function progress.plain(test, ctx): (string?, string?)
	if test.quest then
		local at, why = stands(test, ctx)
		if not at then
			return nil, why
		end
		local path = at[1] .. "." .. at[2]
		if at[3] == at[4] then
			return path .. " = " .. at[3], nil
		end
		return path .. " >= " .. at[3] .. "; " .. path .. " <= " .. at[4], nil
	elseif test.group == "pack" then
		local item, why = ctx.item(test.name)
		if not item then
			return nil, why
		end
		return "pack." .. item .. " " .. test.op .. " " .. words.number(as_number(test.value)), nil
	end
	local _, why = kind_of(test, ctx)
	if why then
		return nil, why
	end
	local of = ""
	if test.of then
		local object, missing = ctx.object(test.of)
		if not object then
			return nil, missing
		end
		of = object .. "."
	end
	return of .. test.group .. "." .. test.name .. " " .. test.op .. " " .. words.number(as_number(test.value)), nil
end

-- Changes ----------------------------------------------------------------

--- A change as what a mission's step does: an effect, or an item to
--- give; or nil and why.
function progress.change(change, ctx)
	if change.group == "pack" then
		local item, why = ctx.item(change.name)
		if not item then
			return nil, nil, why
		elseif change.op ~= "+" or type(change.value) ~= "number" or change.value == 0 or change.value % 1 ~= 0 then
			return nil, nil, "what a player carries is changed by a whole number, such as pack." .. change.name .. " +1 or -1"
		end
		-- One is what a mission gives unless it says.
		return nil, { item = item, count = if change.value ~= 1 then change.value else nil }, nil
	end
	local _, why = kind_of(change, ctx)
	if why then
		return nil, nil, why
	end
	local object, missing = "crew", nil
	if change.of then
		object, missing = ctx.object(change.of)
		if not object then
			return nil, nil, missing
		end
	end
	local effect: any = { object = object, component = change.group, field = change.name }
	effect[if change.op == "=" then "set" else "add"] = change.value
	return effect, nil, nil
end

return progress
