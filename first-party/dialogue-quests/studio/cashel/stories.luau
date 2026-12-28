-- What people say in quests, as the game's Yarn stories: one file for
-- each quest, and `quest-people`, where a talk with anyone in a quest
-- begins. That one goes where the player's quests stand: on to the step
-- they are at, a hint, a new quest, or the character's own story.
--
-- A quest's nodes: `q_<quest>_offer` hands it out; `q_<quest>_<n>` is
-- the choice of step n and `q_<quest>_<n>_<k>` the talk of its task k;
-- `q_<quest>_hint_<n>_<who>`, `_waiting`, `_end_<e>_<who>` and `_later` are lines;
-- and `q_<quest>_with_<who>` goes to whichever of them is next with
-- someone, so a talk runs on through steps without a second press.

local progress = require("./progress")
local quest = require("../core/quest")

local stories = {}

--- The dialogue file where every talk with someone in a quest begins. Its
--- - is one no quest's id has, so a quest called People can't take it.
stories.PEOPLE = "quest-people"

-- Long enough for the mission to take an answer and come to the step
-- that follows, through a check and a change.
local PAUSE = "<<wait 0.25>>"

--- `text` as words of a story: no braces, commands, tags or comments,
--- which would mean something there, and brackets shown as they are.
function stories.text(text: string): string
	text = string.gsub(text, "%c+", " ")
	text = string.gsub(text, "[{}<>#\\]", "")
	text = string.gsub(text, "//+", "/")
	text = string.gsub(text, "[%[%]]", "\\%0")
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

--- A speaker's name: words without a colon.
function stories.speaker(name: string): string
	local out = string.gsub(stories.text(name), "[:\\%[%]]", "")
	return if out == "" then "Someone" else out
end

--- An object's id in a node's title.
local function tag(id: string): string
	return (string.gsub(id, "%-", "__"))
end

--- The node a talk with the character `id` begins at.
function stories.begins(id: string): string
	return "people_" .. tag(id)
end

local function more(id: string): string
	return "more_people_" .. tag(id)
end

--- Whether the character `who` has said their words at the quest's end.
local function thanked(q, who: string): string
	return "$q_" .. q.id .. "_thanked_" .. tag(who)
end

local function stage_of(q): string
	return "$" .. progress.STAGE .. "_" .. q.id
end

local TOLD = "$" .. progress.TALK .. "_" .. progress.TOLD

--- Everyone in the quest and what they have to say: a list, in the order
--- they come up, of `{who, now = {{when, node}}, hints = {{when, node,
--- lines}}, ends = {{when, node, lines}}, offers, waits, after}`.
local function parts_of(entry, ctx)
	local q = entry.quest
	local lay = entry.layout
	local out = {}
	local by = {}
	local function part(who: string)
		local got = by[who]
		if not got then
			got = { who = who, now = {}, hints = {}, ends = {}, offers = false, waits = false, after = false }
			by[who] = got
			table.insert(out, got)
		end
		return got
	end
	local at = stage_of(q)
	if q.start.by == "talk" and q.start.who then
		part(q.start.who).offers = true
	end
	for n, step in lay.steps do
		if step.kind == "choice" and step.who then
			table.insert(part(step.who).now, { when = at .. " == " .. n, node = "q_" .. q.id .. "_" .. n })
		elseif step.kind == "objective" then
			local talks = false
			for k, task in step.tasks do
				if task["do"] == "talk" then
					talks = true
					table.insert(part(task.object).now, {
						when = at .. " == " .. n .. " and " .. TOLD .. " != " .. progress.told(lay, step.id, k),
						node = "q_" .. q.id .. "_" .. n .. "_" .. k,
					})
				end
			end
			if not talks then
				for _, said in quest.talks(step.lines, ctx.people) do
					if ctx.people[said.who] then
						table.insert(part(said.who).hints, {
							when = at .. " == " .. n,
							node = "q_" .. q.id .. "_hint_" .. n .. "_" .. tag(said.who),
							lines = said.lines,
						})
					end
				end
			end
		elseif step.kind == "ending" then
			for _, said in quest.talks(step.lines, ctx.people) do
				if ctx.people[said.who] then
					table.insert(part(said.who).ends, {
						when = at .. " == " .. progress.at_ending(lay, step),
						node = "q_" .. q.id .. "_end_" .. lay.endings[step.id] .. "_" .. tag(said.who),
						lines = said.lines,
					})
				end
			end
		end
	end
	-- Whoever gives it says how it is going at every step with nothing
	-- else of theirs to say.
	if q.start.who and by[q.start.who] and ctx.people[q.start.who] then
		by[q.start.who].waits = true
		by[q.start.who].after = #q.start.later > 0
	end
	return out
end

--- When the quest may be taken now: a condition, and whether it can't be
--- told in a talk.
local function open_when(entry, ctx)
	local q = entry.quest
	local at = stage_of(q)
	local parts = {
		if q.again == "never"
			then at .. " == 0"
			elseif q.again == "always" then "(" .. at .. " == 0 or " .. at .. " >= " .. progress.DONE .. ")"
			else "(" .. at .. " == 0 or " .. at .. " >= " .. progress.FAILED .. ")",
	}
	local problems = {}
	for _, test in q.start.needs do
		local when, why = progress.condition(test, ctx)
		if when then
			table.insert(parts, when)
		else
			table.insert(problems, why)
		end
	end
	return table.concat(parts, " and "), problems
end

local function going_on(q): string
	return stage_of(q) .. " >= 1 and " .. stage_of(q) .. " < " .. progress.DONE
end

--- A quest's own dialogue file, after `header`, and what would stop it
--- working.
function stories.of(entry, ctx, header: { string })
	local q = entry.quest
	local lay = entry.layout
	local problems = {}
	local out = table.clone(header)
	local function add(line: string)
		table.insert(out, line)
	end
	local parts = parts_of(entry, ctx)
	local first = true
	local function node(title: string)
		add("title: " .. title)
		add("tags: quest")
		add("---")
		if first then
			for _, part in parts do
				if #part.ends > 0 then
					add("<<declare " .. thanked(q, part.who) .. " = false>>")
				end
			end
			first = false
		end
	end
	local function done()
		add("===")
		add("")
	end
	local function lines(said, before: string?)
		for _, line in said do
			local words = stories.text(line.says)
			if words ~= "" then
				add((before or "") .. stories.speaker(ctx.called(line.who)) .. ": " .. words)
			end
		end
	end
	local function with(who: string): string
		return "<<jump q_" .. q.id .. "_with_" .. tag(who) .. ">>"
	end

	-- What an answer's words may hold of a story's own marks. One made of
	-- nothing else still needs words to press.
	local function answer(text: string): string
		text = string.gsub(stories.text(text), ":", "\\:")
		return if text == "" then "…" else text
	end

	local start = q.start
	if start.by == "talk" and start.who then
		node("q_" .. q.id .. "_offer")
		local offer = start.offer
		if #offer == 0 then
			offer = { { who = start.who, says = if q.about then q.about .. " Will you help?" else "Will you help me?" } }
		end
		lines(offer)
		add("-> " .. answer(start.yes or quest.YES))
		for _, part in parts do
			if #part.ends > 0 then
				add("    <<set " .. thanked(q, part.who) .. " to false>>")
			end
		end
		add("    <<quest_start " .. q.id .. ">>")
		lines(if #start.accepted > 0 then start.accepted else { { who = start.who, says = "Thank you!" } }, "    ")
		add("    " .. PAUSE)
		add("    " .. with(start.who))
		add("-> " .. answer(start.no or quest.NO))
		lines(
			if #start.declined > 0
				then start.declined
				else { { who = start.who, says = "Come back if you change your mind." } },
			"    "
		)
		done()
	end

	for n, step in lay.steps do
		if step.kind == "choice" and step.who then
			node("q_" .. q.id .. "_" .. n)
			lines(step.asks)
			for k, option in step.options do
				local when = {}
				for _, test in option.needs do
					local one, why = progress.condition(test, ctx)
					if one then
						table.insert(when, one)
					else
						table.insert(problems, { step = step.id, words = why, stops = true })
					end
				end
				add(
					"-> "
						.. answer(option.words)
						.. (if #when > 0 then " <<if " .. table.concat(when, " and ") .. ">>" else "")
				)
				add("    <<set " .. TOLD .. " to " .. progress.told(lay, step.id, k) .. ">>")
				lines(option.reply, "    ")
				-- How people take it is said by nobody: "Mara likes that."
				for _, felt in quest.felt(q, option.changes) do
					add("    " .. stories.speaker(ctx.person(felt.who)) .. " " .. felt.words)
				end
				add("    " .. PAUSE)
				add("    " .. with(step.who))
			end
			done()
		elseif step.kind == "objective" then
			for k, task in step.tasks do
				if task["do"] == "talk" then
					node("q_" .. q.id .. "_" .. n .. "_" .. k)
					local said = quest.said_at(step, k)
					if #said == 0 then
						said = { { who = task.object, says = "I heard you would come." } }
					end
					lines(said)
					add("<<set " .. TOLD .. " to " .. progress.told(lay, step.id, k) .. ">>")
					add(PAUSE)
					add(with(task.object))
					done()
				end
			end
		end
	end

	for _, part in parts do
		for _, hint in part.hints do
			node(hint.node)
			lines(hint.lines)
			done()
		end
		for _, ending in part.ends do
			node(ending.node)
			lines(ending.lines)
			add("<<set " .. thanked(q, part.who) .. " to true>>")
			done()
		end
		if part.waits then
			node("q_" .. q.id .. "_waiting")
			lines(if #start.waiting > 0 then start.waiting else { { who = part.who, says = "How is it going?" } })
			done()
		end
		if part.after then
			node("q_" .. q.id .. "_later")
			lines(start.later)
			done()
		end
		if part.offers or #part.now > 0 then
			node("q_" .. q.id .. "_with_" .. tag(part.who))
			for _, one in part.now do
				add("<<if " .. one.when .. ">>")
				add("    <<jump " .. one.node .. ">>")
				add("<<endif>>")
			end
			for _, one in part.ends do
				add("<<if " .. one.when .. " and not " .. thanked(q, part.who) .. ">>")
				add("    <<detour " .. one.node .. ">>")
				add("    <<jump " .. more(part.who) .. ">>")
				add("<<endif>>")
			end
			done()
		end
	end
	-- A quest nobody has a word in still says it has run, for the file to
	-- hold a node.
	if first then
		node("q_" .. q.id)
		done()
	end
	return table.concat(out, "\n"), problems
end

--- `quest-people`: where a talk with each character in any of `entries`
--- begins. `own` holds the node of the story each has of their own.
--- Gives the text, or nil when nobody is in a quest, everyone it is for
--- as `{who, gives}`, and what would stop it working.
function stories.people(entries, own: { [string]: string }, ctx)
	local problems = {}
	local people = {}
	local by = {}
	for _, entry in entries do
		local when, why = nil, {}
		for _, part in parts_of(entry, ctx) do
			local one = by[part.who]
			if not one then
				one = { who = part.who, gives = false, quests = {} }
				by[part.who] = one
				table.insert(people, one)
			end
			if part.offers then
				one.gives = true
				when, why = open_when(entry, ctx)
				for _, what in why do
					table.insert(problems, { quest = entry.id, words = what, stops = true })
				end
			end
			table.insert(one.quests, { entry = entry, part = part, open = if part.offers then when else nil })
		end
	end
	if #people == 0 then
		return nil, people, problems
	end
	table.sort(people, function(a, b)
		return a.who < b.who
	end)

	local out = {
		"// Where a talk with anyone in a quest begins. The Dialogue and Quest Kit",
		"// writes this file again as quests change: write a character's other talk",
		"// in a file of its own, which they go on to when no quest needs them.",
	}
	local function add(line: string)
		table.insert(out, line)
	end
	for _, one in people do
		add("// own: " .. one.who .. " | " .. (own[one.who] or "-"))
	end
	for n, one in people do
		local mine = own[one.who]
		add("")
		add("title: " .. stories.begins(one.who))
		add("tags: quest")
		add("---")
		if n == 1 then
			add("<<declare $kit_said = false>>")
		end
		add("<<set $kit_said to false>>")
		-- A quest being played again will be thanked for again.
		for _, at in one.quests do
			if #at.part.ends > 0 then
				local q = at.entry.quest
				add("<<if " .. going_on(q) .. ">>")
				add("    <<set " .. thanked(q, one.who) .. " to false>>")
				add("<<endif>>")
			end
		end
		-- What they are needed for now.
		for _, at in one.quests do
			local q = at.entry.quest
			for _, now in at.part.now do
				add("<<if " .. now.when .. ">>")
				add("    <<jump " .. now.node .. ">>")
				add("<<endif>>")
			end
			for _, ending in at.part.ends do
				add("<<if " .. ending.when .. " and not " .. thanked(q, one.who) .. ">>")
				add("    <<detour " .. ending.node .. ">>")
				add("    <<jump " .. more(one.who) .. ">>")
				add("<<endif>>")
			end
		end
		-- How to get on with a quest they know of.
		for _, at in one.quests do
			local q = at.entry.quest
			local hints = at.part.hints
			local word = "if"
			for _, hint in hints do
				add("<<" .. word .. " " .. hint.when .. ">>")
				add("    <<detour " .. hint.node .. ">>")
				add("    <<set $kit_said to true>>")
				word = "elseif"
			end
			if at.part.waits then
				add("<<" .. word .. " " .. going_on(q) .. ">>")
				add("    <<detour q_" .. q.id .. "_waiting>>")
				add("    <<set $kit_said to true>>")
				word = "elseif"
			end
			if word == "elseif" then
				add("<<endif>>")
			end
		end
		-- A new quest. One turned down before is only asked about, where
		-- the character has other things to talk about.
		for _, at in one.quests do
			if at.open then
				local q = at.entry.quest
				local offer = "q_" .. q.id .. "_offer"
				if mine then
					add("<<if " .. at.open .. ' and not visited("' .. offer .. '")>>')
					add("    <<detour " .. offer .. ">>")
					add("    <<set $kit_said to true>>")
					add("<<elseif " .. at.open .. " and not $kit_said>>")
					add('    -> About "' .. string.gsub(stories.text(q.title), ":", "\\:") .. '"')
					add("        <<detour " .. offer .. ">>")
					add("        <<set $kit_said to true>>")
					add("    -> Something else")
					add("<<endif>>")
				else
					add("<<if " .. at.open .. ">>")
					add("    <<detour " .. offer .. ">>")
					add("    <<set $kit_said to true>>")
					add("<<endif>>")
				end
			end
		end
		if mine then
			add("<<jump " .. mine .. ">>")
		else
			-- With nothing new, what they last had to say about a quest.
			for _, at in one.quests do
				local last = table.clone(at.part.ends)
				if at.part.after then
					local stage = stage_of(at.entry.quest)
					last = {
						{
							when = stage .. " >= " .. progress.DONE .. " and " .. stage .. " < " .. progress.FAILED,
							node = "q_" .. at.entry.id .. "_later",
						},
					}
				end
				for _, one_last in last do
					add("<<if " .. one_last.when .. " and not $kit_said>>")
					add("    <<detour " .. one_last.node .. ">>")
					add("    <<set $kit_said to true>>")
					add("<<endif>>")
				end
			end
			add("<<if not $kit_said>>")
			add("    " .. stories.speaker(ctx.called(one.who)) .. " has nothing to say right now.")
			add("<<endif>>")
		end
		add("===")
		-- After one quest's thanks: the next one, if they have one the player
		-- never had.
		local thanks = false
		for _, at in one.quests do
			thanks = thanks or #at.part.ends > 0
		end
		if thanks then
			add("")
			add("title: " .. more(one.who))
			add("tags: quest")
			add("---")
			for _, at in one.quests do
				if at.open then
					add("<<if " .. stage_of(at.entry.quest) .. " == 0 and " .. at.open .. ">>")
					add("    <<jump q_" .. at.entry.quest.id .. "_offer>>")
					add("<<endif>>")
				end
			end
			add("===")
		end
	end
	return table.concat(out, "\n") .. "\n", people, problems
end

--- The stories of their own that the text of `quest-people` remembers:
--- the node of each character's, or "-" where they had none.
function stories.own(text: string): { [string]: string }
	local out = {}
	for who, node in string.gmatch(text, "\n// own: (%S+) | (%S+)") do
		out[who] = node
	end
	return out
end

return stories
