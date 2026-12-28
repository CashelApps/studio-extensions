-- Draw quest: opens a quest in the editor, drawing it from the game when
-- it has no drawing, or starts a new one there.

local board = require("./cashel/board")
local build = require("./cashel/build")
local game = require("./game")
local graph = require("./core/graph")
local quest = require("./core/quest")
local talk = require("./talk")
local util = require("./util")

-- What a new drawing holds before the person makes it theirs.
local SHAPES = {
	job = function(who: string?)
		return {
			{ id = "first_job", kind = "objective", title = "The first job", tasks = {}, next = "done" },
			{ id = "done", kind = "ending", title = "Done" },
		}
	end,
	choice = function(who: string?)
		return {
			{ id = "first_job", kind = "objective", title = "The first job", tasks = {}, next = "decide" },
			{
				id = "decide",
				kind = "choice",
				who = who,
				asks = {},
				options = { { words = "One way", next = "one_ending" }, { words = "The other way", next = "other_ending" } },
			},
			{ id = "one_ending", kind = "ending", title = "One ending" },
			{ id = "other_ending", kind = "ending", title = "The other ending" },
		}
	end,
	chase = function(who: string?)
		return {
			{ id = "hunt", kind = "race", title = "Whichever comes first", routes = {}, next = "done" },
			{ id = "done", kind = "ending", title = "Done" },
			{ id = "got_away", kind = "ending", title = "They got away", outcome = "failed" },
		}
	end,
}

function run(input)
	local arguments = input.arguments or {}
	local doc = board.read()
	local list = build.quests(game)
	local wanted = util.given(arguments, "quest")
	if wanted then
		local one = board.pick(doc, list, wanted)
		local _, _, start = graph.read(one)
		board.write(doc)
		return {
			says = one.title .. " is open in the quest editor.",
			graph = one.id,
			page = board.PAGE,
			chosen = if start then start.id elseif one.nodes[1] then one.nodes[1].id else nil,
		}
	end

	local title = util.given(arguments, "new_title")
	if not title then
		error("Give the new quest a title, such as The Miller's Debt.", 0)
	end
	title = util.cut((string.gsub(title, "[\r\n]+", " ")), 80)
	local old, entry = board.find(doc, list, title)
	if old or entry then
		error("There is a quest called " .. title .. " already: open that one, or give this one another title.", 0)
	end
	local who = util.given(arguments, "new_who")
	if who then
		local object, near = talk.find(game, who)
		if not object then
			error(talk.missing(who, near), 0)
		end
		who = object.id
	end
	local shape = SHAPES[util.given(arguments, "new_shape") or "job"] or SHAPES.job
	-- Not yet a quest that works, so only its shape is read.
	local q = quest.read({
		title = title,
		start = { by = if who then "talk" else "by_itself", who = who },
		steps = shape(who),
	})
	local drawn = graph.write(q)
	drawn.id = board.free(doc, drawn.id)
	board.put(doc, drawn)
	board.write(doc)
	util.show({ new_title = "" })
	return {
		says = "Started " .. title .. " in the quest editor. Fill in its steps, then press Put it in the game.",
		graph = drawn.id,
		page = board.PAGE,
		chosen = drawn.nodes[1].id,
	}
end
