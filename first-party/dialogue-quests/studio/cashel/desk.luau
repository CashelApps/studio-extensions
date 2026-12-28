-- What the quest tools share: putting a quest in the game with its
-- drawing beside it, and saying in words what came of it.

local board = require("./board")
local build = require("./build")
local graph = require("../core/graph")
local json = require("../json")
local quest = require("../core/quest")
local screens = require("../screens")
local util = require("../util")

local desk = {}

--- `problems` in words, one each, the ones that stop the quest first.
function desk.words(problems): ({ string }, { string })
	local stops, advice = {}, {}
	for _, problem in problems do
		local words = (if problem.step then problem.step .. ": " else "") .. problem.words
		local list = if problem.stops then stops else advice
		if not util.has(list, words) then
			table.insert(list, words)
		end
	end
	return stops, advice
end

--- The quest's endings, each as data and as a line that says the shortest
--- way there.
function desk.endings(q)
	local out = {}
	local lines = {}
	for _, one in quest.endings(q) do
		local way = {}
		for _, on in one.way do
			table.insert(way, on.words)
		end
		table.insert(out, {
			id = one.ending.id,
			title = one.ending.title,
			outcome = one.ending.outcome,
			way = way,
		})
		table.insert(
			lines,
			one.ending.title
				.. (if one.ending.outcome == "failed" then " (failed)" else "")
				.. (if #way > 0 then ": " .. table.concat(way, ", then ") else "")
		)
	end
	return out, lines
end

--- Puts what `build.make` made in the game, as one change, with the
--- screens that show quests kept in step. Gives words about whatever else
--- that brought.
function desk.put(game, made): { string }
	local edits = made.edits
	local notes = table.clone(made.notes)
	local shown, words = screens.follow(game, made.entries, made.ctx, made.old)
	for _, edit in shown do
		table.insert(edits, edit)
	end
	if words then
		table.insert(notes, words)
	end
	local titles = {}
	local changes = true
	for _, one in made.all do
		table.insert(titles, one.quest.title)
		changes = changes and one.before ~= nil
	end
	if #edits == 0 then
		-- Pressed again with nothing drawn since.
		table.insert(notes, "it was already as it is drawn, so nothing changed")
		return notes
	end
	-- The kit's own behaviours go in first in the run's one change, so the
	-- objects can wear them.
	studio.take_own_parts({ parts = { "quest", "quest_talk" } })
	studio.apply_game_edits({
		edits = edits,
		reason = (if changes then "Change " else "Add ")
			.. (if #titles == 1 then "the quest " .. titles[1] else #titles .. " quests"),
	})
	return notes
end

-- " It is told by Mara and The Miller."
local function people_words(made, one): string
	local names = {}
	for _, person in made.people do
		for _, at in person.quests do
			if at.entry == one.entry then
				table.insert(names, made.ctx.called(person.who))
			end
		end
	end
	return if #names > 0 then " It is told by " .. util.join(names) .. "." else ""
end

--- What is said of the quests of `made`, once they are in the game.
function desk.said(made, notes: { string }): string
	local out = {}
	for _, one in made.all do
		local q = one.quest
		local _, endings = desk.endings(q)
		local _, advice = desk.words(one.problems)
		table.insert(
			out,
			string.format(
				"%s (%s) is in the game: %d step%s and %d ending%s.%s",
				q.title,
				q.id,
				#q.steps - #endings,
				if #q.steps - #endings == 1 then "" else "s",
				#endings,
				if #endings == 1 then "" else "s",
				people_words(made, one)
			)
		)
		for _, ending in endings do
			table.insert(out, "- " .. ending)
		end
		if #advice > 0 then
			table.insert(out, "Worth a look: " .. table.concat(advice, "; ") .. ".")
		end
	end
	if #notes > 0 then
		table.insert(out, "Also: " .. table.concat(notes, "; ") .. ".")
	end
	return table.concat(out, "\n")
end

--- What a tool says when `title` was not put in the game, after `before`.
function desk.stopped(title: string, problems, before: string): string
	local stops, advice = desk.words(problems)
	local out = before .. " " .. title .. ":\n- " .. table.concat(stops, "\n- ")
	if #advice > 0 then
		out ..= "\nWorth a look: " .. table.concat(advice, "; ") .. "."
	end
	return out
end

-- Where the drawings a stopped write left are kept: {[graph] = mark}.
local DRAFTS = "drafts"

-- The quest of the drawing `one` as a short mark, to see later whether
-- anyone has changed it.
local function mark_of(one): string
	local text = json.encode((quest.read((board.quest(one)))))
	local sum = 0
	for n = 1, #text do
		sum = (sum * 33 + string.byte(text, n)) % 2 ^ 40
	end
	return #text .. "." .. sum
end

-- What to say when a quest is there already under the id of `q`, and
-- only naming the id may replace it.
local function taken(q, entry, one, pasted: boolean?): string
	local what = if entry
		then "The quest " .. entry.quest.title .. " (" .. q.id .. ") already exists"
		else "A drawing called " .. one.title .. " (" .. q.id .. ") already exists in the quest editor"
	return what
		.. (
			if pasted
				then ". Turn on Replace quests with the same id (replace_quests) to put this one in its place."
				else ". Give this one another title, or give the id " .. q.id .. " to replace it."
		)
end

--- Writes the loosely written quests of `givens`: draws each in the editor
--- and, unless `how.only_draw`, puts them in the game, all or none. Two
--- titles can come to one id, so a quest or drawing that is there already
--- is replaced only where the quest given names that id itself, or for
--- `how.pasted` ones, which all name one, where `how.replace` says so. A
--- quest that is stopped leaves the drawing there as it was, and has one
--- of its own, with what is wrong marked on it, only where there was none.
--- Gives what the tool answers.
function desk.make(game, givens, how)
	how = how or {}
	local doc = board.read()
	local list = build.quests(game)
	local drafts = studio.read_store({ key = DRAFTS })
	if type(drafts) ~= "table" then
		drafts = {}
	end
	local wanted = {}
	local olds = {}
	for n, given in givens do
		local q = quest.read(given)
		local old, entry = board.at(doc, list, q.id)
		if old and not entry and drafts[old.id] == mark_of(old) then
			-- What a stopped write left, and nobody has touched: this is
			-- that quest again, put right.
			old = nil
			wanted[n] = { quest = given, graph = q.id }
			continue
		end
		if (old or entry) and not how.replace and (how.pasted or type(given) ~= "table" or given.id ~= q.id) then
			error(taken(q, entry, old, how.pasted), 0)
		end
		olds[n] = old
		wanted[n] = {
			quest = given,
			graph = if entry then entry.graph or entry.id elseif old then old.id else board.free(doc, q.id),
		}
	end
	local made = build.make(game, wanted)
	local answer = { quests = {}, built = made.edits ~= nil and not how.only_draw, problems = {} }
	local stopped = {}
	local drew = {}
	local kept, before = false, false
	for n, one in made.all do
		local q = one.quest
		local stops = desk.words(one.problems)
		for _, words in stops do
			table.insert(answer.problems, if #made.all > 1 then q.title .. ": " .. words else words)
		end
		if #stops > 0 then
			table.insert(stopped, desk.stopped(q.title, one.problems, "What stops"))
		end
		before = before or one.before ~= nil
		local shown = { quest = q.id, title = q.title, endings = desk.endings(q) }
		if olds[n] and not answer.built and not how.only_draw then
			kept = true
			shown.graph = olds[n].id
		elseif #q.steps > 0 then
			local drawn = graph.write(q, olds[n], one.unread)
			drawn.id = wanted[n].graph
			local _, from, start = graph.read(drawn)
			board.mark(drawn, one.problems, from, start)
			board.put(doc, drawn)
			table.insert(drew, drawn)
			shown.graph = drawn.id
			if not answer.page then
				answer.page = board.PAGE
				answer.chosen = start.id
			end
		end
		table.insert(answer.quests, shown)
	end
	if answer.built then
		answer.says = desk.said(made, desk.put(game, made))
	elseif #stopped > 0 then
		answer.says = (if before then "Nothing changed in the game" else "Nothing is in the game yet")
			.. (
				if #drew > 0
					then ", and the drawing in the quest editor is marked"
					elseif kept then ", and the drawing in the quest editor is as it was"
					else ""
			)
			.. ".\n"
			.. table.concat(stopped, "\n")
	else
		answer.says = "Drew it in the quest editor. It isn't in the game yet."
	end
	board.write(doc)
	-- Only drawings that are still there are worth knowing again.
	local known = studio.object()
	for _, one in doc.graphs do
		known[one.id] = drafts[one.id]
	end
	for _, drawn in drew do
		known[drawn.id] = if #stopped > 0 then mark_of(drawn) else nil
	end
	studio.write_store({ key = DRAFTS, value = known })
	return answer
end

return desk
