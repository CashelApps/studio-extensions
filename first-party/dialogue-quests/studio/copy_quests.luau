-- Copy quests: the game's quests as plain data, for another game or for
-- another engine's version of the kit. Nothing in it is Cashel's: the
-- people, places and items in it are names, which `write_quest` looks up
-- in the game it is pasted into.

local board = require("./cashel/board")
local build = require("./cashel/build")
local game = require("./game")
local json = require("./json")
local util = require("./util")

function run(input)
	local wanted = util.given(input.arguments or {}, "quest")
	local doc = board.read()
	local list = build.quests(game)
	local out = {}
	if wanted then
		local _, entry = board.find(doc, list, wanted)
		if not entry then
			error('The game has no quest called "' .. wanted .. '": put it in the game first. ' .. board.names(doc, list), 0)
		end
		table.insert(out, entry.quest)
	else
		for _, entry in list do
			table.insert(out, entry.quest)
		end
	end
	if #out == 0 then
		error("The game has no quests to copy yet.", 0)
	end
	local text = json.encode({ format = 1, quests = out })
	util.show({ copy_text = text })
	return {
		says = (if #out == 1 then out[1].title .. " as data" else #out .. " quests as data") .. ", for write_quest in another game:\n" .. text,
		text = text,
	}
end
