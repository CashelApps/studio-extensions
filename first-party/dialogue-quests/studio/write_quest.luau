-- Write quest: a whole quest from words or data, drawn in the editor and
-- put in the game. It is how the assistant makes quests, and how a quest
-- copied out of another game comes in.

local desk = require("./cashel/desk")
local game = require("./game")
local json = require("./json")
local util = require("./util")

function run(input)
	local arguments = input.arguments or {}
	local given = arguments.quest
	local text = util.given(arguments, "quest_text")
	local list = nil
	if type(given) == "table" and next(given) ~= nil then
		list = { given }
	elseif text then
		local ok, value = pcall(json.decode, text)
		if not ok or type(value) ~= "table" then
			error("The quest text isn't JSON the kit can read: paste the whole of what Copy quests gave.", 0)
		end
		list = if type(value.quests) == "table" then value.quests elseif value[1] then value else { value }
	end
	if not list or #list == 0 then
		error("Give the quest: its title, start and steps.", 0)
	end
	local answer = desk.make(game, list, {
		only_draw = arguments.only_draw == true,
		-- Every quest copied out of a game names an id, so that alone
		-- doesn't say to replace the one this game has.
		pasted = list[1] ~= given,
		replace = arguments.replace_quests == true,
	})
	util.show({ quest_said = answer.says })
	return answer
end
