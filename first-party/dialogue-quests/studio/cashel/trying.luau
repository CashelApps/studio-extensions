-- The quest being tried on the Try it page: what the player has done in
-- it so far and what was so before they took it. It is played again from
-- its start each time, so a change to the drawing shows at once.

local play = require("../core/play")
local quest = require("../core/quest")
local words = require("../core/words")

local trying = {}

-- Where it is kept between presses: {graph, acts, having}.
local KEEP = "try"

--- What is being tried: `{graph?, acts, having?}`.
function trying.kept()
	local kept = studio.read_store({ key = KEEP })
	if type(kept) ~= "table" or type(kept.acts) ~= "table" then
		return { acts = {} }
	end
	return kept
end

function trying.keep(kept)
	studio.write_store({ key = KEEP, value = kept })
end

-- What the person says is so before the quest starts: values by name, and
-- how other quests stand.
local function read_having(text: string?)
	local values, quests = {}, {}
	for _, line in words.lines(text) do
		local test = words.read_test(line)
		if test and test.quest then
			if test.is == "ended" then
				quests[test.quest] = { state = "done", ending = test.ending }
			else
				quests[test.quest] = { state = test.is }
			end
		elseif test and test.op == "=" then
			values[play.key(test)] = test.value
		else
			error('"' .. line .. '": write what is so before it starts, a line each, such as coins.count = 5, facts.told or quest lamp done', 0)
		end
	end
	return values, quests
end

--- A run of `q` that isn't taken yet, with the game's own values as it
--- starts and `having` over them. `ctx` knows the game's names.
function trying.begin(q, ctx, having: string?)
	local values, quests = read_having(having)
	for _, list in { quest.tests(q), quest.changes(q) } do
		for _, one in list do
			if one.group then
				local key = play.key(one)
				if values[key] == nil then
					values[key] = ctx.starts(one)
				end
			end
		end
	end
	local run = play.new(values)
	run.quests = quests
	-- Which answer the player gave, by the step that asked.
	run.answers = {}
	return run
end

--- The act `id` as the player could do it in `run` now, or nil.
function trying.find(q, run, ctx, id: string)
	for _, act in play.acts(q, run, ctx.called) do
		if act.act == id then
			return act
		end
	end
	return nil
end

--- Does `act` in `run`.
function trying.act(q, run, act: string)
	local step = run.step
	play.act(q, run, act)
	local n = tonumber(string.match(act, "^answer%.(%d+)$"))
	if n then
		run.answers[step] = n
	end
end

--- Does `acts` in `run`, up to the first the player can't do any more, as
--- the drawing changed since. Calls `each(one, act)` before each and
--- `after()` once it is done. Gives how many it did.
function trying.through(q, run, ctx, acts: { string }, each: any?, after: any?): number
	for n, act in acts do
		local one = trying.find(q, run, ctx, act)
		if not one or not one.open then
			return n - 1
		end
		if each then
			each(one, act)
		end
		trying.act(q, run, act)
		if after then
			after()
		end
	end
	return #acts
end

return trying
