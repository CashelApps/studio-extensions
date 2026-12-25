-- Take away: removes a crowd, a reaction, the traffic or the town's own
-- people from the game. A route's points go with it; what people stopped
-- at, and the town's houses, stay.

local game = require("./cashel/game")
local say = require("./core/say")

function run(input)
	game.needs_3d()
	local args = input.arguments or {}
	local what = args.what or args.crowd or game.handed(input)
	if what == nil or what == "" then
		error("Choose what to take away.", 0)
	end
	local _, by_id = game.crowds()
	-- A crowd of the game's may be called `town` itself.
	if what == "town" and by_id[what] == nil then
		local town = game.town()
		if town == nil then
			error("This game's town has no people to take away.", 0)
		end
		local change = game.changes()
		change:forget_town(town)
		change:apply("Living Crowds takes the townspeople away")
		return { says = string.format("%s moved out. Their homes and shops are still there, and Undo brings them back.", if town.people == 1 then "1 person has" else say.count(town.people) .. " people have") }
	end
	local row = by_id[what]
	for _, part in ipairs({ "cue", "traffic" }) do
		for _, one in ipairs(if row then {} else game.carrying(part)) do
			if one.id == what then
				row = one
			end
		end
	end
	if row == nil then
		error("`" .. tostring(what) .. "` isn't a crowd, a reaction, the traffic or the town.", 0)
	end
	local change = game.changes()
	change:delete(row.id)
	change:apply("Living Crowds takes away " .. row.name)
	return { says = "“" .. row.name .. "” is gone. Undo brings it back." }
end
