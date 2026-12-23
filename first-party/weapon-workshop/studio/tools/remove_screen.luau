-- Takes the workshop's screen and its block on the HUD out of the game. The
-- kit, the weapons and what players own stay.

local common = require("../common")
local screens = require("../screens")

function run(input)
	local edits = screens.remove()
	if #edits == 0 then
		error("The game has no workshop screen to take out. Nothing changed.", 0)
	end
	common.apply(edits, "Take out the weapon workshop's screen")
	return common.tell(input.arguments or {}, "screen", "The workshop's screen is out of the game. The kit and its weapons stay.")
end
