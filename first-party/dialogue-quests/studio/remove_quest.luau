-- Remove quest: takes a quest out of the game, with everything the kit
-- wrote for it. Its drawing stays in the editor unless asked, so it can
-- be put back.

local board = require("./cashel/board")
local build = require("./cashel/build")
local game = require("./game")
local screens = require("./screens")
local util = require("./util")

function run(input)
	local arguments = input.arguments or {}
	local wanted = util.given(arguments, "quest")
	if not wanted then
		error("Say which quest to take out: its title or id.", 0)
	end
	local doc = board.read()
	local list, _, old = build.quests(game)
	local one, entry = board.find(doc, list, wanted)
	local id = if entry then entry.id elseif old[string.lower(wanted)] then string.lower(wanted) else nil
	if not one and not id then
		error('There is no quest called "' .. wanted .. '". ' .. board.names(doc, list), 0)
	end
	local title = if entry then entry.quest.title elseif one then one.title else id
	if not id and arguments.drawing ~= true then
		error(title .. " isn't in the game, so its drawing is all there is of it. Say to take the drawing away too (drawing) to lose it.", 0)
	end
	local said = {}
	if id then
		local gone, why = build.remove(game, id)
		if not gone then
			error(title .. " can't go yet. " .. why .. ".", 0)
		end
		local shown = screens.follow(game, gone.entries, gone.ctx, gone.old)
		for _, edit in shown do
			table.insert(gone.edits, edit)
		end
		studio.apply_game_edits({ edits = gone.edits, reason = "Take out the quest " .. title })
		table.insert(said, title .. " is out of the game")
	end
	if arguments.drawing == true then
		for n, drawn in doc.graphs do
			if drawn == one then
				table.remove(doc.graphs, n)
				table.insert(said, "its drawing is gone")
				break
			end
		end
	elseif entry then
		-- The drawing outlives the quest, so it can go back in.
		if not one then
			board.pick(doc, list, id)
		end
		table.insert(said, "its drawing is still in the quest editor")
	end
	board.write(doc)
	return { says = util.join(said) .. ".", quest = id }
end
