-- Show play: the kit's work in the game as a player meets it, for the
-- pages that show the game itself. The Studio tries it on a copy, so
-- nothing it does is ever in the game: Add screens, Build quest and Make
-- them talk are what change that.

local game = require("./game")
local shown = require("./cashel/shown")

local SHOWS = { look = shown.look, quest = shown.quest, talk = shown.talk }

function run(input)
	local arguments = input.arguments or {}
	if arguments.trial ~= true then
		error(
			"This only shows a copy of the game on the kit's own pages. Use add_screens for a look, try_quest to play a quest a step at a time, and give_talk to have someone talk.",
			0
		)
	end
	local show = SHOWS[arguments.what]
	if not show then
		error("Say what to show: look, quest or talk.", 0)
	end
	local made = show(game, arguments)
	if made.parts then
		studio.take_own_parts({ parts = made.parts })
	end
	if #made.edits > 0 then
		studio.apply_game_edits({ edits = made.edits, reason = "Show it on a copy" })
	end
	return { says = made.says }
end
