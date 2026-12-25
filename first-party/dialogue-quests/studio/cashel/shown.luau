-- The game with the kit's work on it, for the pages that show it: what a
-- look does to its talk box, tracker and journal, a quest from the step it
-- is being tried at, and someone starting their story. Each gives the
-- edits that make a copy of the game show it, and what it shows in words.
-- Nothing here is for the game itself.

local board = require("./board")
local build = require("./build")
local meet = require("./meet")
local mission = require("./mission")
local place = require("./place")
local play = require("../core/play")
local progress = require("./progress")
local quest = require("../core/quest")
local screens = require("../screens")
local stories = require("./stories")
local talk = require("../talk")
local trying = require("./trying")
local util = require("../util")
local words = require("../core/words")

local shown = {}

-- What a look is shown with ------------------------------------------------

-- How much of a quest's words a look is shown with, so that a long one
-- still fits.
local MOST_LINE = 160
local MOST_ANSWER = 90
local MOST_ANSWERS = 5
local MOST_PAGES = 6
local MOST_ACTS = 60

-- The quest a look is shown with in a game that has none: anyone could ask
-- it, in any kind of game.
local STRANGER = "A stranger"
local SAMPLE = {
	id = "sample",
	title = "A Helping Hand",
	about = "Someone lost everything they carry on the way here.",
	start = { by = "talk", who = STRANGER },
	steps = {
		{
			id = "ask",
			kind = "choice",
			who = STRANGER,
			asks = "You look like someone who can help. Will you?",
			note = "A stranger asked for my help.",
			options = {
				{ words = "Of course. What do you need?", next = "find", changes = "standing.a_stranger + 30" },
				{ words = "What is it worth to you?", next = "find" },
				{ words = "I know who took them.", next = "find", needs = "facts.knows" },
				{ words = "Not today.", next = "no" },
			},
		},
		{
			id = "find",
			kind = "objective",
			tasks = "collect 5 lost things\ntalk to " .. STRANGER,
			next = "yes",
		},
		{ id = "yes", kind = "ending", title = "They have everything back" },
		{ id = "no", kind = "ending", outcome = "failed", title = "You walked on" },
	},
}

local function plain(text: string, most: number): string
	-- A story's own brackets are written apart, and a screen's aren't.
	return util.cut(string.gsub(stories.text(text), "\\([%[%]])", "%1"), most)
end

-- The quests a look is shown with: the game's own, or the sample.
local function quests_of(game)
	local list, by, old = build.quests(game)
	local ctx: any = place.new(game, by, old)
	if #list > 0 then
		return list, ctx, old
	end
	local q = quest.read(SAMPLE)
	local entry = { id = q.id, number = 1, quest = q, layout = progress.layout(q, 1) }
	ctx.quests = { [q.id] = entry }
	return { entry }, ctx, {}
end

-- The talk box as someone asks for an answer: the first choice of any
-- quest, or its offer.
local function asking(list, ctx)
	local function story(lines, answers)
		local last = lines[#lines]
		return {
			talking = true,
			choosing = true,
			waiting = false,
			speaker = "",
			text = "",
			last_speaker = if last then stories.speaker(ctx.called(last.who)) else "",
			last_text = if last then plain(last.says, MOST_LINE) else "",
			options = answers,
		}
	end
	for _, entry in list do
		local q = entry.quest
		for _, step in entry.layout.steps do
			if step.kind == "choice" and #step.options > 1 then
				local run = trying.begin(q, ctx)
				local answers = {}
				for n, option in step.options do
					if n <= MOST_ANSWERS then
						table.insert(answers, {
							number = n,
							text = plain(option.words, MOST_ANSWER),
							available = play.passes(q, run, option.needs),
						})
					end
				end
				return story(step.asks, answers)
			end
		end
	end
	local q = list[1].quest
	local offer = q.start.offer
	if #offer == 0 then
		offer = { { who = q.start.who or STRANGER, says = "Will you help me?" } }
	end
	return story(offer, {
		{ number = 1, text = plain(q.start.yes or quest.YES, MOST_ANSWER), available = true },
		{ number = 2, text = plain(q.start.no or quest.NO, MOST_ANSWER), available = true },
	})
end

-- The step `step` of `entry` as the tracker reads it. Part of the way
-- through what it asks, unless `done` says which of its tasks are.
local function on_step(entry, ctx, step, done)
	local q = entry.quest
	local goals = {}
	local said = {}
	local marker = ""
	for n, task in step.tasks or {} do
		local need = task.count or 1
		-- One of several is met, and one that counts is half way.
		local met = if done then done[n] == true else n > 1 and n == #step.tasks and not step.any
		local have = if met then need elseif done then 0 else need // 2
		local object = task.object and ctx.object(task.object) or ""
		if task["do"] == "talk" and marker == "" then
			marker = object
		end
		local says = plain(words.task_says(task, ctx.called), MOST_LINE)
		table.insert(said, says)
		table.insert(goals, { says = says, need = need, have = have, left = need - have, done = met, object = object })
	end
	local seconds = if step.seconds then step.seconds // 2 else 0
	return {
		id = q.id,
		title = plain(q.title, 80),
		about = plain(q.about or "", MOST_LINE),
		says = plain(
			step.title
				or (if step.kind == "choice" then "Talk to " .. ctx.called(step.who or "") else table.concat(said, ", ")),
			MOST_LINE
		),
		step_id = step.id,
		seconds_left = seconds,
		time = if step.seconds then string.format("%d:%02d", seconds // 60, seconds % 60) else "",
		marker = marker,
		goals = goals,
	}
end

-- The tracker on the step that shows the most of it: something to count,
-- more than one thing to do, a time.
local function tracking(list, ctx)
	local best, most = nil, -1
	for _, entry in list do
		for _, step in entry.layout.steps do
			if step.kind == "objective" then
				local worth = (if #step.tasks > 1 then 2 else 0) + (if step.seconds then 1 else 0)
				for _, task in step.tasks do
					worth += if (task.count or 1) > 1 then 4 else 0
				end
				if worth > most then
					best, most = on_step(entry, ctx, step), worth
				end
			end
		end
	end
	return best or on_step(list[1], ctx, list[1].layout.steps[1])
end

-- A player part of the way through `entry`: past their first answer, or
-- at its end with `whole`.
local function walked(entry, ctx, whole: boolean)
	local q = entry.quest
	local run = trying.begin(q, ctx)
	local been = {}
	for _ = 1, MOST_ACTS do
		local chosen, least = nil, math.huge
		for _, act in play.acts(q, run, ctx.called) do
			local spoils = act.act == "late" or string.sub(act.act, 1, 5) == "fail."
			local times = been[(run.step or "") .. act.act] or 0
			-- One it hasn't tried yet, so that it comes out of a circle.
			if (act.open or run.state == "open") and not spoils and times < least then
				chosen, least = act.act, times
			end
		end
		if not chosen then
			break
		end
		been[(run.step or "") .. chosen] = least + 1
		if run.state == "open" then
			-- Whatever it takes to be given it has been done.
			q = table.clone(q)
			q.start = table.clone(q.start)
			q.start.needs = {}
		end
		local answered = string.match(chosen, "^answer") ~= nil
		trying.act(q, run, chosen)
		if answered and not whole and run.state == "taken" then
			break
		end
	end
	return run
end

-- The journal of a player with one quest in hand and one behind them.
local function reading(list, ctx, old)
	local me: any = { [progress.STAGE] = {}, [progress.LOG] = {}, standing = {} }
	local missions = {}
	local entries = {}
	for n, entry in list do
		if n > MOST_PAGES then
			break
		end
		table.insert(entries, entry)
		local run = if n <= 2 then walked(entry, ctx, n == 2) else { state = "open", notes = {}, answers = {}, values = {} }
		local _, _, number = progress.at(entry.id, run, ctx)
		me[progress.STAGE][entry.id] = number
		me[progress.LOG][entry.id] = progress.log(entry.layout, run.notes, run.answers)
		for name in quest.standings(entry.quest) do
			local value = run.values["standing." .. name]
			me.standing[name] = (me.standing[name] or 0) + (if type(value) == "number" then value else 0)
		end
		if run.state == "taken" then
			table.insert(missions, on_step(entry, ctx, quest.step(entry.quest, run.step), run.done))
		end
	end
	local first = true
	for id in old do
		me["quest_" .. id] = { status = if first then 1 else 0 }
		first = false
	end
	return { entries = entries, old = old, me = me }, missions
end

local PARTS = { "talk", "tracker", "markers", "journal" }

--- The game's own screens in the look `screens_look` with some of its
--- quests on them: `look_shows` says whether as someone talks (`talk`), on
--- a quest (`quest`) or in the journal (`journal`).
function shown.look(game, arguments)
	local name = screens.pick(game, util.given(arguments, "screens_look"))
	local parts = {}
	for _, part in PARTS do
		parts[part] = arguments["screens_" .. part] ~= false
	end
	local list, ctx, old = quests_of(game)
	local shows = util.given(arguments, "look_shows") or "talk"
	local quiet = {
		talking = false,
		choosing = false,
		waiting = false,
		speaker = "",
		text = "",
		last_speaker = "",
		last_text = "",
		options = {},
	}
	local seen
	if shows == "journal" then
		local journal, missions = reading(list, ctx, old)
		seen = { journal = journal, missions = missions }
	elseif shows == "quest" then
		seen = { story = quiet, missions = { tracking(list, ctx) } }
	else
		seen = { story = asking(list, ctx), missions = { tracking(list, ctx) } }
	end
	local what = if shows == "journal"
		then "The journal"
		elseif shows == "quest" then "A quest under way"
		else "Someone asking"
	return {
		edits = screens.sampled(game, name, parts, seen, ctx),
		says = what .. " in the " .. string.gsub(name, "_", "-") .. " look" .. (if screens.restyled(game)
			then ", under the game's own colours and lettering"
			else "") .. ". The words are an example.",
	}
end

-- A quest from where it is being tried ---------------------------------------

-- Adds the edits `more` to `edits`.
local function put_all(edits, more)
	for _, edit in more do
		table.insert(edits, edit)
	end
end

-- The dialogue a talk waits in until the quest it is about has caught up.
local WAITS = "kit-shown"

-- The edits that have `who` start talking as soon as the game does, once
-- `edits` are in.
local function speaks(game, edits, who: string)
	local object = game.object(who)
	local id = object and game.behaviour_of(object, "dialogue")
	for _, edit in edits do
		if edit.edit == "attach_behaviour" and edit.object == who and edit.kind == "dialogue" then
			id = edit.behaviour
		end
	end
	if not id then
		return {}
	end
	return {
		{
			edit = "set_dialogue",
			dialogue = WAITS,
			text = "title: kit_shown\n---\n<<wait 0.5>>\n<<jump " .. stories.begins(who) .. ">>\n===\n",
		},
		{
			edit = "configure_behaviour",
			object = who,
			behaviour = id,
			settings = { story = "kit_shown", starts = "when_near" },
		},
	}
end

-- The HUD as `edits` leave it, and the edit that writes it, if one does.
local function hud_after(game, edits)
	for n = #edits, 1, -1 do
		local edit = edits[n]
		if edit.edit == "replace_screen" and edit.screen == screens.HUD then
			return edit.source, edit
		end
	end
	return game.hud() or "", nil
end

-- Adds the kit's talk box to `edits` when no screen of the game shows what
-- people say, so that a talk can be seen. Says that the game has none yet.
local function hears(game, edits, entries, ctx, old): string
	local hud = hud_after(game, edits)
	if screens.shows_talk(hud) then
		return ""
	end
	local parts = screens.parts_of(hud)
	parts.talk = true
	put_all(edits, (screens.edits(game, screens.pick(game), parts, entries, ctx, old)))
	return " The game has no talk box yet: Screens puts one in."
end

-- Who the player is with at the step `run` is at, or nil.
local function company(q, run, ctx): string?
	if run.state == "open" then
		return if q.start.by == "talk" or q.start.by == "near" then q.start.who else nil
	end
	local step = quest.step(q, if run.state == "taken" then run.step else run.ending)
	if not step then
		return nil
	elseif step.kind == "choice" then
		return step.who
	elseif step.kind == "objective" then
		for n, task in step.tasks do
			if task["do"] == "talk" and not run.done[n] then
				return task.object
			end
		end
	elseif step.kind == "ending" then
		local said = quest.talks(step.lines, ctx.people)[1]
		return said and said.who
	end
	return nil
end

-- The edits that have every player start with what `run` holds by now, and
-- what of it they are handed as items: `{item, count}` each.
local function carrying(game, q, run, ctx)
	local edits = {}
	local gives = {}
	local seen = {}
	local function set(object: string, component: string, field: string, value: any)
		table.insert(edits, {
			edit = "set_setting",
			target = { on = "state", object = object, component = component, field = field },
			value = value,
		})
	end
	for _, list in { quest.tests(q), quest.changes(q) } do
		for _, one in list do
			local key = one.group and play.key(one)
			if not key or seen[key] then
				continue
			end
			seen[key] = true
			local value = run.values[key]
			if one.group == "pack" then
				local item = ctx.item(one.name)
				local count = if type(value) == "number" then value else 0
				if item and count > 0 then
					table.insert(gives, { item = item, count = count })
				end
			elseif value ~= nil then
				local was = ctx.starts(one)
				if was == nil then
					was = if type(value) == "boolean" then false else 0
				end
				local kind = ctx.value(one)
				if kind and value ~= was then
					local typed = if type(value) == "boolean" then { bool = value } else { [kind] = value }
					if one.of then
						set(one.of, one.group, one.name, typed)
					else
						for _, player in game.players() do
							set(player.id, one.group, one.name, typed)
						end
					end
				end
			end
		end
	end
	for id, stands in run.quests do
		local component, field, number = progress.at(id, stands, ctx)
		if component and field and number and number > 0 then
			for _, player in game.players() do
				set(player.id, component, field, { int = number })
			end
		end
	end
	return edits, gives
end

--- The quest that is being tried on the Try it page, in the game, from the
--- step the page is at.
function shown.quest(game)
	local kept = trying.kept()
	local doc = board.read()
	local list = build.quests(game)
	local drawn, entry = board.known(doc, list, kept.graph)
	if not drawn then
		error("Pick a quest to try first.", 0)
	end
	local made = build.make(game, { { quest = board.quest(drawn, entry), graph = drawn.id } })
	local one = made.all[1]
	if not made.edits then
		for _, problem in one.problems do
			if problem.stops then
				error(one.quest.title .. " can't play yet: " .. problem.words .. ".", 0)
			end
		end
	end
	local q, ctx = one.quest, made.ctx
	entry = one.entry
	local run = trying.begin(q, ctx, kept.having)
	trying.through(q, run, ctx, kept.acts)

	local edits = made.edits
	put_all(edits, (screens.follow(game, made.entries, ctx, made.old)))
	local had, gives = carrying(game, q, run, ctx)
	put_all(edits, had)
	local at = ""
	if run.state ~= "open" then
		local here = if run.state == "taken" then run.step else run.ending
		local step = quest.step(q, here)
		if not step then
			-- It failed on the way, with no ending of its own to show.
			error(q.title .. " failed here: step back to play on.", 0)
		end
		local notes = {}
		for _, id in run.notes do
			-- The step it goes on at writes its own as it starts.
			if id ~= here then
				table.insert(notes, id)
			end
		end
		table.insert(edits, {
			edit = "set_mission",
			mission = q.id,
			definition = mission.of(entry, ctx, {
				step = here,
				done = run.done,
				log = progress.log(entry.layout, notes, run.answers),
				gives = gives,
			}),
		})
		local holder = build.holder(game, q.id)
		table.insert(edits, {
			edit = "configure_behaviour",
			object = holder.id,
			behaviour = holder.quest,
			settings = { starts = "by_itself", needs = "", again = "always" },
		})
		at = if step.kind == "ending" then step.title else step.title or ""
	end
	local who = company(q, run, ctx)
	if who then
		put_all(edits, speaks(game, edits, who))
		put_all(edits, meet.edits(game, who))
	end
	local lacks = if who then hears(game, edits, made.entries, ctx, made.old) else ""
	if #kept.acts > 1 then
		-- It isn't new to a player who has got this far.
		local hud, edit = hud_after(game, edits)
		local quiet = screens.unannounced(hud)
		if edit then
			edit.source = quiet
		elseif quiet ~= hud then
			table.insert(edits, { edit = "replace_screen", screen = screens.HUD, source = quiet })
		end
	end
	return {
		edits = edits,
		parts = { "quest", "quest_talk" },
		says = q.title
			.. (if run.state == "open" then " before it is taken" elseif at ~= "" then ": " .. at else "")
			.. (if who then ", with " .. ctx.called(who) else "")
			.. "."
			.. lacks,
	}
end

-- Someone starting their story -----------------------------------------------

--- The character `talk_character` starting at the node `talk_node`, or the
--- first who talks in the game when nobody is named.
function shown.talk(game, arguments)
	local wanted = util.given(arguments, "talk_character")
	local object, node = nil, util.given(arguments, "talk_node")
	if wanted then
		local near
		object, near = talk.find(game, wanted)
		if not object then
			error(talk.missing(wanted, near), 0)
		end
	else
		for _, one in game.objects() do
			if not object and not one.template and game.behaviour_of(one, "dialogue") then
				object = one
			end
		end
		if not object then
			error("Nobody talks in the game yet: name a character and where their story starts.", 0)
		end
		node = nil
	end
	local _, dialogue = game.behaviour_of(object, "dialogue")
	local edits = {}
	if node or not dialogue then
		local starts, commands = talk.start(game, object, node)
		node = starts
		edits = talk.give(game, object, node, { starts = "when_near", commands = commands }).edits
	else
		local id = game.behaviour_of(object, "dialogue")
		node = dialogue.settings.story
		table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = id, settings = { starts = "when_near" } })
	end
	local reach = dialogue and dialogue.settings.reach
	put_all(edits, meet.edits(game, object.id, if type(reach) == "number" then reach else nil))
	local list, by, old = build.quests(game)
	local lacks = hears(game, edits, list, place.new(game, by, old), old)
	return {
		edits = edits,
		says = object.name
			.. (if type(node) == "string" and node ~= "" then " starting at " .. node else " talking")
			.. "."
			.. lacks,
	}
end

return shown
