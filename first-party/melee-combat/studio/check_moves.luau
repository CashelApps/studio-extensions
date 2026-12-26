-- The check-moves tool: reads a move set, from words or from the combo
-- editor, and says what is wrong and what is worth fixing. From the editor,
-- each note lands on its move and once nothing is wrong Practice
-- opens on the new moves.
local Common = require("./common")
local Frames = require("./frames")
local Moves = require("./moves")
local Core = Common.Core

function run(input)
	local args = input.arguments or {}
	local text = Common.given(args.moves)
	local kept, graph, ids, notes, page
	if text == nil then
		kept = studio.read_panel({ part = Common.EDITOR })
		graph = Moves.find(kept, args.graph)
		if graph == nil then
			error("The combo editor is empty. Open a fighter's moves or a style in it first, or give the moves in words.", 0)
		end
		text, ids, notes = Moves.text(graph)
	end
	notes = notes or {}
	local set, problems = Core.read(text)
	local found = {}
	for _, note in ipairs(notes) do
		found[#found + 1] = { node = note.node, port = note.port, move = note.node, words = note.words, tone = note.tone }
	end
	local function add(note)
		found[#found + 1] = { node = ids and ids[note.move or ""], move = note.move, words = note.words, tone = note.tone or "red" }
	end
	for _, problem in ipairs(problems) do
		add(problem)
	end
	-- What it is like to fight with only means something once it reads.
	if #problems == 0 then
		for _, note in ipairs(Frames.look_over(set)) do
			add(note)
		end
	end
	local wrong = 0
	for _, note in ipairs(found) do
		wrong += if note.tone == "yellow" then 0 else 1
	end

	local best = Frames.best(set, Core.rules())
	local title, more, status
	if wrong > 0 then
		status, title = "error", wrong .. (if wrong == 1 then " mistake" else " mistakes") .. " to fix"
		more = found[1].words
	else
		status = if #found > 0 then "warning" else "success"
		title = if #found > 0 then #found .. (if #found == 1 then " thing" else " things") .. " worth a look" else "Reads cleanly"
		more = #set.order .. " moves. Best string: " .. (if #best.moves > 0
			then table.concat(best.moves, ", ") .. " for " .. Core.plain(best.damage) .. " damage."
			else "none yet.")
	end
	if graph then
		local marks = {}
		for i, note in ipairs(found) do
			if i <= 64 and note.node then
				marks[#marks + 1] = { node = note.node, port = note.port, words = string.sub(note.words, 1, 200), tone = note.tone }
			end
		end
		graph.marks = marks
		studio.write_panel({ part = Common.EDITOR, state = kept })
		local lines = {}
		for i, note in ipairs(found) do
			if i <= 12 then
				lines[i] = { words = note.words, tone = if note.tone == "yellow" then "warning" else "error" }
			end
		end
		local shown = { words = text, notes = lines }
		Common.said(shown, "checked", status, title, more)
		-- The practice keeps the last moves that read until these do.
		if wrong == 0 then
			shown.moves = text
			page = Common.TABS.frames
			local held = Common.weapon(graph.id)
			Common.practise(text, nil, held and held.id)
		end
		Common.show(Common.BAR, shown)
	end
	return {
		reads = wrong == 0,
		moves = text,
		notes = found,
		page = page,
		says = title .. ". " .. more,
	}
end
