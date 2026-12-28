-- Real up close: the people a player comes near turn into real characters
-- and melt back into the crowd once the player has gone.

local game = require("./cashel/game")
local days = require("./core/days")
local say = require("./core/say")

function run(input)
	local args = input.arguments or {}
	local crowd = game.crowd(input, args.crowd)
	local becomes = args.becomes or ""
	if becomes ~= "" and game.object(becomes) == nil then
		error("There is no object `" .. tostring(becomes) .. "` for them to become.", 0)
	end
	local reach = args.within or 6
	-- A picture's middle is over its feet by a share of its own height, so
	-- in a flat game each of the crowd's people has a lift of their own. And
	-- a flat object isn't turned as a model is: it plays the animation drawn
	-- for the way they looked.
	local lift, lifts, ways = args.lift or 0, {}, {}
	if game.flat() then
		local looks = if becomes ~= "" then { { id = becomes } } else crowd.looks
		for _, look in ipairs(looks) do
			local row = game.object(look.id)
			if row then
				if becomes ~= "" then
					lift = args.lift or game.lift(row)
				else
					table.insert(lifts, look.id .. " " .. days.short(args.lift or game.lift(row), 2))
				end
				local stands = game.stands(look.id)
				if stands then
					table.insert(ways, look.id .. " " .. stands)
				end
			end
		end
	end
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
		lift = { "number", lift },
		lifts = { "text", table.concat(lifts, ", ") },
		ways = { "text", table.concat(ways, ", ") },
	}, has)
	change:apply("Living Crowds brings people to life")
	local kind = if becomes ~= "" then "“" .. becomes .. "”" else "real characters that look the same"
	return {
		says = string.format("Up to %s of “%s” within %g %s of a player become %s, and melt back once the player has gone.", say.people(args.most or 6), crowd.name, reach, game.unit(), kind),
		crowd = crowd.id,
	}
end
