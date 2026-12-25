-- Add traffic: keeps cars driving the roads round every player, made from
-- the game's own car templates.

local game = require("./cashel/game")
local days = require("./core/days")
local say = require("./core/say")

function run(input)
	local args = input.arguments or {}
	local why = game.no_traffic()
	if why then
		error(why, 0)
	end
	if not game.has_lanes() then
		error("There are no roads for cars yet. Draw some first.", 0)
	end
	local cars = game.cars()
	local by_id, names = {}, {}
	for _, car in ipairs(cars) do
		by_id[car.id] = car
		table.insert(names, car.id)
	end
	local ids = args.cars
	if ids == nil or #ids == 0 then
		ids = names
	end
	if #ids == 0 then
		error("The game has no car to drive yet. Make a car, turn on its Template setting so copies can be made of it, and try again.", 0)
	end
	local change = game.changes()
	local list = {}
	for _, id in ipairs(ids) do
		local car = by_id[id]
		if car == nil then
			error("`" .. tostring(id) .. "` isn't a car template. " .. (if #names > 0 then "The game's are " .. table.concat(names, ", ") .. "." else "Turn on its Template setting first."), 0)
		end
		-- A car with nobody at the wheel, or nowhere to go, would only stand.
		if car.driver == nil then
			change:set(id, "driver", "text", "traffic")
		end
		if not car.goes then
			change:set(id, "driver_roam", "bool", true)
		end
		table.insert(list, id .. " " .. days.short(math.max(0.1, (args.shares and args.shares[id]) or 1), 2))
	end
	local holder = game.traffic()
	local id
	if holder then
		id = holder.id
	else
		id = change:id("traffic")
		change:create(id, "Traffic", { scene = game.scene() })
	end
	local near = args.appear_near or 90
	change:behave(id, "traffic", {
		cars = { "text", table.concat(list, ", ") },
		most = { "int", args.most_cars or 24 },
		near = { "number", near },
		far = { "number", math.max(args.appear_far or near + 130, near + 20) },
	}, holder ~= nil)
	change:apply("Living Crowds adds traffic")
	return {
		says = string.format("Up to %s drive the roads round each player, from %s. They appear %g metres away or more, and there are fewer at night.", say.some(args.most_cars or 24, "car"), say.some(#ids, "kind"), near),
		object = id,
	}
end
