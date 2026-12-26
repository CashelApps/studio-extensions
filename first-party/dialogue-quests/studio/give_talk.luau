-- Make them talk: a character starts a conversation at a node of the
-- game's stories, when a player presses Talk near them or comes near.

local game = require("./game")
local util = require("./util")
local talk = require("./talk")

function run(input)
	local arguments = input.arguments or {}
	local who = util.given(arguments, "object") or util.given(arguments, "talk_character")
	if not who then
		error("Say which character talks: pick them in the Objects tab, or type their name.", 0)
	end
	local object, near = talk.find(game, who)
	if not object then
		error(talk.missing(who, near), 0)
	end

	local node, commands, owner = talk.start(game, object, util.given(arguments, "talk_node"))
	local given = talk.give(game, object, node, {
		starts = util.given(arguments, "talk_starts"),
		commands = commands,
	})
	if #given.edits == 0 then
		local says = object.name .. " already starts talking at " .. node .. "."
		util.show({ talk_said = says })
		return { says = says }
	end
	local reason = "Make " .. object.name .. " talk"
	studio.apply_game_edits({ edits = given.edits, reason = reason })
	local starts = util.given(arguments, "talk_starts")
	local says = object.name .. " starts talking at " .. node .. " (in " .. owner .. ")"
	if starts == "when_near" then
		says ..= ", as soon as a player comes near"
	elseif starts == "on_press" then
		says ..= ", when a player presses Talk near them"
	end
	says ..= "."
	if #given.words > 0 then
		says ..= " Also " .. util.join(given.words) .. "."
	end
	util.show({ talk_said = says })
	return { says = says }
end
