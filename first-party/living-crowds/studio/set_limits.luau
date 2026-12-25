-- Set limits: how many of a crowd's people are drawn at once, and how far
-- away.

local game = require("./cashel/game")
local say = require("./core/say")

function run(input)
	local args = input.arguments or {}
	local world = game.world()
	if world.id == nil then
		error("The game has no world object to keep its limits on.", 0)
	end
	if args.seen_from and world.distance == nil then
		error("A 2D game draws whoever is in its picture, however far that is. Change `most_drawn` instead.", 0)
	end
	local change = game.changes()
	local most, far = args.most_drawn or world.figures, args.seen_from or world.distance
	if args.most_drawn then
		change:set(world.id, "crowd_figures", "int", args.most_drawn)
	end
	if args.seen_from then
		change:set(world.id, "crowd_distance", "number", args.seen_from)
	end
	if #change.list == 0 then
		error(if far then "Give `most_drawn`, `seen_from` or both." else "Give `most_drawn`.", 0)
	end
	change:apply("Living Crowds sets how many people are drawn")
	return { says = string.format("At most %s people are drawn at once%s.", say.count(most), if far then string.format(", out to %g metres", far) else "") }
end
