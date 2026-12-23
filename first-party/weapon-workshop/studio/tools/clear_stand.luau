-- Takes the weapon stand out of the game.

local common = require("../common")
local standing = require("../standing")

function run(input)
	local edits = standing.remove()
	if #edits == 0 then
		error("The game has no weapon stand. Nothing changed.", 0)
	end
	common.apply(edits, "Take out the weapon stand")
	return common.tell(input.arguments or {}, "fitting", "The weapon stand is out of the game.")
end
