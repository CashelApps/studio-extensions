-- Fills the popup's lists from a world of digging words.
local Kit = require("./kit")
local Page = require("./page")

local Show = {}

--- Fills the lists from `read`, the same words `World.read` answers.
--- `extra` goes in with them.
function Show.world(read, figures, extra)
	local values = Page.fill({
		layers = read.layers,
		veins = read.veins,
		ground = read.ground,
		tools = read.tools,
		bags = read.bags,
		surface = read.surface,
		blocks = figures.blocks,
	})
	for key, value in extra or {} do
		values[key] = value
	end
	Kit.show(values)
end

return Show
