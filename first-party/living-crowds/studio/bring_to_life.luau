-- Real up close: the people a player comes near turn into real characters
-- and melt back into the crowd once the player has gone.

local game = require("./cashel/game")
local say = require("./core/say")

function run(input)
	game.needs_3d()
	local args = input.arguments or {}
	local crowd = game.crowd(input, args.crowd)
	local becomes = args.becomes or ""
	if becomes ~= "" and game.object(becomes) == nil then
		error("There is no object `" .. tostring(becomes) .. "` for them to become.", 0)
	end
	local reach = args.within or 6
	local change = game.changes()
	local has = false
	for _, row in ipairs(game.carrying("passers")) do
		has = has or row.id == crowd.id
	end
	change:behave(crowd.id, "passers", {
		becomes = { "text", becomes },
		reach = { "number", reach },
		leaves = { "number", math.max(args.leaves or reach + 8, reach + 1) },
		most = { "int", args.most or 6 },
		lift = { "number", args.lift or 0 },
	}, has)
	change:apply("Living Crowds brings people to life")
	local kind = if becomes ~= "" then "“" .. becomes .. "”" else "real characters that look the same"
	return {
		says = string.format("Up to %s of “%s” within %g metres of a player become %s, and melt back once the player has gone.", say.people(args.most or 6), crowd.name, reach, kind),
		crowd = crowd.id,
	}
end
