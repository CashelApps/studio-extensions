-- Build quest: puts a quest drawn in the editor in the game, or changes
-- the one there to match its drawing. What stops it is marked on the
-- drawing, and then the game stays as it was.

local board = require("./cashel/board")
local build = require("./cashel/build")
local desk = require("./cashel/desk")
local game = require("./game")
local util = require("./util")

function run(input)
	local doc = board.read()
	local list = build.quests(game)
	local one, entry = board.pick(doc, list, util.given(input.arguments or {}, "graph"))
	local loose, from, start, problems = board.quest(one, entry)
	local made = build.make(game, { { quest = loose, graph = one.id } })
	local result = made.all[1]
	for _, problem in result.problems do
		table.insert(problems, problem)
	end
	board.mark(one, problems, from, start)
	board.write(doc)
	local stops = desk.words(problems)
	local answer = { quest = result.quest.id, graph = one.id, built = #stops == 0, problems = stops }
	if answer.built then
		answer.endings = desk.endings(result.quest)
		answer.says = desk.said(made, desk.put(game, made))
	else
		answer.says = desk.stopped(one.title, problems, "Not in the game yet. What stops")
	end
	util.show({ quest_said = answer.says })
	return answer
end
