-- Draw map: puts every crowd on the town map as it is now, seen from above
-- with the roads and the biggest buildings round it.

local game = require("./cashel/game")
local map = require("./core/map")

function run(input)
	local crowds, _, stops = game.crowds()
	local items, cards = map.draw(crowds, stops, game.roads(), game.blocks())
	if items == nil then
		game.show({ map_items = {}, map_cards = {} })
		return { says = "This game has no crowds to put on a map yet." }
	end
	game.show({ map_items = items, map_cards = cards, map_view = { fit = true } })
	return { says = string.format("The map shows %d crowds and %d places people stop at.", #crowds, #stops) }
end
