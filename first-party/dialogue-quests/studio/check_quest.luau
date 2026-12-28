-- Check quest: what would stop a drawn quest working or leave a player
-- stuck, marked on its nodes, and the way to each of its endings. The
-- game stays as it is.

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
	local stops, advice = desk.words(problems)
	local endings, lines = desk.endings(result.quest)
	local says
	if #stops > 0 then
		says = desk.stopped(one.title, problems, "What stops")
	else
		says = string.format(
			"Nothing stops %s. It has %d ending%s:\n%s",
			one.title,
			#lines,
			if #lines == 1 then "" else "s",
			table.concat(lines, "\n")
		)
		if #advice > 0 then
			says ..= "\nWorth a look: " .. table.concat(advice, "; ") .. "."
		end
	end
	util.show({ quest_said = says })
	return { says = says, graph = one.id, ready = #stops == 0, problems = stops, advice = advice, endings = endings }
end
