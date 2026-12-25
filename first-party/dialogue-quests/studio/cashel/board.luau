-- The quest editor's drawings: finding the one a tool is asked about,
-- reading it as a quest, and marking what is wrong on its nodes. The
-- panel keeps them with the game's Studio notes; a quest that was never
-- drawn, or whose drawing was thrown away, is drawn from the game.

local graph = require("../core/graph")
local quest = require("../core/quest")
local util = require("../util")

local board = {}

--- The editor's panel, and the popup page it fills.
board.PART = "quest_board"
board.PAGE = "editor"

local MOST_GRAPHS = 64

--- Every drawing, as the panel keeps them.
function board.read()
	local doc = studio.read_panel({ part = board.PART })
	if type(doc) ~= "table" then
		doc = {}
	end
	if type(doc.graphs) ~= "table" then
		doc.graphs = {}
	end
	return doc
end

--- Keeps the drawings `doc`.
function board.write(doc)
	studio.write_panel({ part = board.PART, state = doc })
end

local function low(text: any): string
	return string.lower(util.trim(tostring(text or "")))
end

--- Which quest of the game `one` is the drawing of, or nil.
function board.entry_of(one, list)
	for _, entry in list do
		if (entry.graph or entry.id) == one.id then
			return entry
		end
	end
	return nil
end

--- The drawing of the quest `entry`, or nil when it has none.
function board.of(doc, entry)
	for _, one in doc.graphs do
		if one.id == (entry.graph or entry.id) then
			return one
		end
	end
	return nil
end

--- The drawing and the quest that `wanted` names, by the id or title of
--- either; nil for both when nothing is called that.
function board.find(doc, list, wanted: string)
	wanted = low(wanted)
	local as_id = quest.id_of(wanted, 40)
	for _, one in doc.graphs do
		if one.id == wanted then
			return one, board.entry_of(one, list)
		end
	end
	for _, entry in list do
		if entry.id == wanted or entry.id == as_id or low(entry.quest.title) == wanted then
			return board.of(doc, entry), entry
		end
	end
	for _, one in doc.graphs do
		if low(one.title) == wanted then
			return one, board.entry_of(one, list)
		end
	end
	return nil, nil
end

--- The drawing and the quest with exactly the id `id`; nil for either
--- that there isn't.
function board.at(doc, list, id: string)
	for _, entry in list do
		if entry.id == id then
			return board.of(doc, entry), entry
		end
	end
	for _, one in doc.graphs do
		if one.id == id and not board.entry_of(one, list) then
			return one, nil
		end
	end
	return nil, nil
end

--- An id for a new drawing: `id`, or `id` with the first number that no
--- drawing has. A drawing keeps the id it began with, so one that has
--- another title by now may still have the id this title makes.
function board.free(doc, id: string): string
	local taken = {}
	for _, one in doc.graphs do
		taken[one.id] = true
	end
	local free = id
	local n = 2
	while taken[free] do
		free = id .. "_" .. n
		n += 1
	end
	return free
end

--- What the game has, in words, for when a quest isn't found.
function board.names(doc, list): string
	local out = {}
	for _, entry in list do
		table.insert(out, entry.quest.title)
	end
	for _, one in doc.graphs do
		if not board.entry_of(one, list) then
			table.insert(out, one.title)
		end
	end
	return if #out > 0 then "The quests are " .. util.join(out) .. "." else "There are no quests yet."
end

-- Draws the quest `entry`, which has no drawing, as the one it goes with.
local function drawing(doc, entry)
	local drawn = graph.write(entry.quest)
	drawn.id = entry.graph or entry.id
	return board.put(doc, drawn)
end

--- The drawing a tool works on: the one `wanted` names, drawn from the
--- game when it has none, or the only one there is. Stops with words when
--- there is none.
function board.pick(doc, list, wanted: string?)
	if not wanted then
		if #doc.graphs == 1 then
			return doc.graphs[1], board.entry_of(doc.graphs[1], list)
		elseif #doc.graphs == 0 and #list == 1 then
			return drawing(doc, list[1]), list[1]
		end
		error("Say which quest: its title or id. " .. board.names(doc, list), 0)
	end
	local one, entry = board.find(doc, list, wanted)
	if one then
		return one, entry
	elseif entry then
		return drawing(doc, entry), entry
	end
	error('There is no quest called "' .. wanted .. '". ' .. board.names(doc, list), 0)
end

--- As [`board.pick`], and nil for both when nothing is called `wanted`.
function board.known(doc, list, wanted: string?)
	local one, entry = nil, nil
	if wanted then
		one, entry = board.find(doc, list, wanted)
	end
	return one or entry and drawing(doc, entry), entry
end

--- Puts `drawn` among the drawings, in place of the one with its id.
function board.put(doc, drawn)
	for n, one in doc.graphs do
		if one.id == drawn.id then
			doc.graphs[n] = drawn
			return drawn
		end
	end
	if #doc.graphs >= MOST_GRAPHS then
		error("The editor holds at most " .. MOST_GRAPHS .. " drawings: take one away first.", 0)
	end
	table.insert(doc.graphs, drawn)
	return drawn
end

--- The drawing `one` as a loosely written quest, which node each step came
--- from, the start's node, and what is wrong with the drawing itself.
--- `entry` is the quest it was built as, whose id it keeps.
function board.quest(one, entry)
	local loose, from, start, led = graph.read(one)
	if entry then
		loose.id = entry.id
	end
	local problems = {}
	if not start then
		table.insert(problems, { words = "The drawing has no Start: add one, and join it to the first step", stops = true })
	elseif not led then
		table.insert(problems, { words = "Join the Start to the first step", stops = true })
	end
	return loose, from, start, problems
end

--- Marks `problems` on the nodes of `one`, in place of the marks it had.
function board.mark(one, problems, from, start)
	local marks = {}
	for _, problem in problems do
		local node = (problem.step and from[problem.step]) or (start and start.id)
		if node and #marks < 100 then
			table.insert(marks, {
				node = node,
				words = util.cut(problem.words, 200),
				tone = if problem.stops then "red" else "yellow",
			})
		end
	end
	one.marks = marks
end

return board
