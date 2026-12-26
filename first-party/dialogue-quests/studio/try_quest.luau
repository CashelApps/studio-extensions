-- Try quest: plays a drawn quest here, a step at a time, without the
-- game: what people say, what the journal notes, what changes and where
-- each answer leads. What the player did is kept as a list, and played
-- again from the start each time, so going back is taking one off it and
-- a change to the drawing shows at once. The game stays as it is.

local board = require("./cashel/board")
local build = require("./cashel/build")
local game = require("./game")
local place = require("./cashel/place")
local play = require("./core/play")
local quest = require("./core/quest")
local trying = require("./cashel/trying")
local util = require("./util")
local words = require("./core/words")

local MOST_ACTS = 200
local MOST_SHOWN = 80

-- How each thing said looks in the log.
local LOOKS = {
	line = { icon = "chat", color = "secondary" },
	you = { icon = "person", color = "accent" },
	did = { icon = "check", color = "accent" },
	felt = { icon = "heart", color = "pink" },
	note = { icon = "book", color = "yellow" },
	change = { icon = "bolt", color = "secondary" },
	["end"] = { icon = "flag", color = "success" },
}

-- Plays `acts` from the start. One that can't be done any more, as the
-- drawing changed, ends it there. Gives the run, the log, and how many
-- acts it did.
local function replay(q, ctx, acts, having)
	local run = trying.begin(q, ctx, having)
	local log = {}
	local function add(kind: string, what: string, who: string?)
		local look = LOOKS[kind]
		table.insert(log, {
			id = tostring(#log + 1),
			kind = kind,
			who = if who then ctx.called(who) else "",
			words = what,
			icon = look.icon,
			color = if kind == "end" and run.state == "failed" then "error" else look.color,
		})
	end
	for _, line in q.start.offer do
		add("line", line.says, line.who)
	end
	local did = trying.through(q, run, ctx, acts, function(one, act)
		local spoken = string.match(act, "^answer%.") or act == "start" and q.start.by == "talk"
		add(if spoken then "you" else "did", one.words, if spoken then "You" else nil)
	end, function()
		for _, said in run.said do
			add(said.kind, said.words, if said.kind == "felt" then ctx.person(said.who) else said.who)
		end
	end)
	return run, log, did
end

local function state_words(q, run): (string, string)
	if run.state == "open" then
		return "Not taken yet", "neutral"
	elseif run.state == "taken" then
		return "Under way", "blue"
	end
	local ending = quest.step(q, run.ending)
	local how = if ending then ": " .. ending.title else ""
	return (if run.state == "done" then "Done" else "Failed") .. how, if run.state == "done" then "green" else "red"
end

function run(input)
	local arguments = input.arguments or {}
	local act = util.given(arguments, "act") or "look"
	local kept = trying.kept()
	local wanted = util.given(arguments, "graph")
	local doc = board.read()
	local list, by, old = build.quests(game)
	if act == "look" and not wanted and not board.known(doc, list, kept.graph) then
		return {
			says = "No quest is being tried. Press Try it on one.",
			trying = false,
			graph = "",
			title = "",
			stands = "",
			tone = "neutral",
			now = "",
			wrong = "",
			over = false,
			can_back = false,
			acts = {},
			others = {},
			log = {},
			journal = {},
			no_journal = true,
			changed = {},
			nothing_changed = true,
		}
	end
	local one, entry = board.pick(doc, list, wanted or kept.graph)
	local loose, _, _, problems = board.quest(one, entry)
	local q, more = quest.read(loose)
	for _, problem in more do
		table.insert(problems, problem)
	end
	for _, problem in quest.check(q) do
		table.insert(problems, problem)
	end
	local ctx = place.new(game, by, old)
	place.settle(q, ctx)

	local acts = {}
	if type(arguments.acts) == "table" then
		-- A whole play at once, for the assistant: nothing of it is kept.
		for _, id in arguments.acts do
			table.insert(acts, tostring(id))
		end
	elseif act ~= "restart" and kept.graph == one.id then
		acts = kept.acts
	end
	local having = util.given(arguments, "having")
	if not having and arguments.having == nil and kept.graph == one.id and type(kept.having) == "string" then
		having = kept.having
	end

	-- A quest with a loose end can still be tried as far as it goes.
	local function through(list)
		local ok, run, log, did = pcall(replay, q, ctx, list, having)
		if not ok then
			error(one.title .. " can't be tried yet: " .. tostring(run) .. ".", 0)
		end
		return run, log, did
	end
	if act == "back" then
		acts = table.move(acts, 1, #acts - 1, 1, {})
	elseif act ~= "look" and act ~= "restart" then
		local now = through(acts)
		local chosen = trying.find(q, now, ctx, act)
		if not chosen then
			error(act .. " can't be done now.", 0)
		elseif not chosen.open then
			error('"' .. chosen.words .. '" needs a condition that isn\'t met: say what is so before it starts under Before it starts.', 0)
		elseif #acts >= MOST_ACTS then
			error("That is as far as one try goes: start it over.", 0)
		end
		acts = table.move(acts, 1, #acts, 1, {})
		table.insert(acts, act)
	end
	local now, log, did = through(acts)
	local stopped = nil
	if did < #acts then
		if type(arguments.acts) == "table" then
			local could = {}
			for _, able in play.acts(q, now, ctx.called) do
				table.insert(could, able.act .. ' "' .. able.words .. '"' .. (if able.open then "" else " (its condition isn't met)"))
			end
			stopped = acts[did + 1]
				.. " can't be done there: "
				.. (if #could > 0 then "the player could do " .. table.concat(could, ", ") else "the quest is over")
		end
		acts = table.move(acts, 1, did, 1, {})
	end
	if act ~= "look" and type(arguments.acts) ~= "table" then
		trying.keep({ graph = one.id, acts = acts, having = having or "" })
		-- The page's own view of the game starts again from here.
		util.next("try_at")
	end

	local answer = {
		trying = true,
		graph = one.id,
		title = one.title,
		state = now.state,
		ending = now.ending,
		acts = {},
		others = {},
		log = {},
		journal = {},
		changed = {},
		can_back = #acts > 0,
		over = now.state == "done" or now.state == "failed",
		wrong = "",
		having = having or "",
		page = if act == "look" then nil else "try",
	}
	answer.stands, answer.tone = state_words(q, now)
	for _, able in play.acts(q, now, ctx.called) do
		local other = able.act == "late" or string.sub(able.act, 1, 5) == "fail."
		table.insert(if other then answer.others else answer.acts, {
			id = able.act,
			words = able.words,
			open = able.open,
			shut = not able.open,
			why = if able.open then "" else "Its condition isn't met",
		})
	end
	local step = now.state == "taken" and quest.step(q, now.step)
	answer.now = if step
		then step.title or (if step.kind == "choice" then "Talk to " .. ctx.called(step.who or "") else "")
		else ""
	-- The newest matters most, and a long play is cut from its start.
	for n = math.max(1, #log - MOST_SHOWN + 1), #log do
		table.insert(answer.log, log[n])
	end
	for _, id in now.notes do
		table.insert(answer.journal, { id = id, words = quest.step(q, id).note })
	end
	local first = through({}).values
	local keys = {}
	for key, value in now.values do
		local was = first[key]
		if was == nil then
			was = if type(value) == "boolean" then false else 0
		end
		if value ~= was then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	for _, key in keys do
		local value = now.values[key]
		table.insert(answer.changed, {
			id = key,
			value = if type(value) == "boolean" then (if value then "yes" else "no") else words.number(value),
		})
	end
	answer.no_journal = #answer.journal == 0
	answer.nothing_changed = #answer.changed == 0
	for _, problem in problems do
		if problem.stops then
			answer.wrong = (if problem.step then problem.step .. ": " else "") .. problem.words
			break
		end
	end

	local ending = quest.step(q, now.ending)
	local said = {
		one.title
			.. (if now.state == "open"
				then " isn't taken yet"
				elseif now.state == "taken" then " is under way"
				elseif now.state == "done" then " is done"
				else " failed")
			.. (if ending then ": " .. ending.title else "")
			.. ".",
	}
	for _, entry_said in answer.log do
		table.insert(said, "- " .. (if entry_said.who ~= "" then entry_said.who .. ": " else "") .. entry_said.words)
	end
	if stopped then
		table.insert(said, "It stopped there. " .. stopped .. ".")
	elseif #answer.acts > 0 then
		local could = {}
		for _, able in answer.acts do
			table.insert(could, able.id .. ' "' .. able.words .. '"' .. (if able.open then "" else " (its condition isn't met)"))
		end
		table.insert(said, "The player can now do: " .. table.concat(could, ", ") .. ".")
	end
	answer.stopped = stopped
	answer.says = table.concat(said, "\n")
	return answer
end
