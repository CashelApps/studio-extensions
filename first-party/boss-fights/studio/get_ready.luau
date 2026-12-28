-- Brings the plugin's parts into the game, or up to date, and gives every
-- player what a fight needs of them, so everything in the window can be
-- tried before anything is made.
local Game = require("./game")

function run()
	local look = Game.look()
	local had = Game.ready(look)
	local ok, why = pcall(function()
		return studio.take_own_parts({})
	end)
	if not ok and not had then
		error("The parts couldn't be brought in: " .. tostring(why), 0)
	end
	if not look.scene then
		return { says = "The parts are in. The game has no scene yet: make one, then a fight." }
	end
	local edits = {}
	Game.templates(edits, look)
	local gave = Game.players_ready(edits, look, true)
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = "Boss Fights: get the game ready" })
	end
	return {
		says = (had and "The game's Boss Fights parts are up to date." or "This game is ready: try a fight in the preview, then make it.")
			.. (gave > 0 and " The player had no health, so they were given 100." or ""),
	}
end
