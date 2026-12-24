-- Choose a crowd: opens one of the popup's pages with a crowd chosen on it,
-- or with a kind of place chosen for a new one.

local game = require("./cashel/game")
local kinds = require("./core/kinds")

function run(input)
	local args = input.arguments or {}
	if args.start then
		if kinds.of(args.start) == nil then
			error("`start` is one of " .. table.concat(kinds.names(), ", ") .. ".", 0)
		end
		game.show({ kind = args.start })
		return { says = "Draw where they go, then make it.", page = "place" }
	end
	-- A card on the town map is the crowd it stands for.
	local which = args.card or args.crowd
	local page = args.page or "people"
	if (which == nil or which == "") and game.handed(input) == nil then
		-- A page about the whole game, or one with its own list to pick from.
		return { says = "Pick a crowd on the page.", page = page }
	end
	local crowd = game.crowd(input, which)
	game.show({ crowd = crowd.id })
	return {
		says = "“" .. crowd.name .. "” is chosen.",
		crowd = crowd.id,
		page = page,
	}
end
