-- People stop here: makes an object somewhere people of the crowds round
-- it stop on their way: a stall, a busker, a shop window or a bench.

local game = require("./cashel/game")

function run(input)
	game.needs_3d()
	local args = input.arguments or {}
	local ids = args.objects or { args.object or game.handed(input) }
	if #ids == 0 then
		error("Choose what they should stop at in the scene, or give `objects`.", 0)
	end
	local change = game.changes()
	local names = {}
	for _, id in ipairs(ids) do
		local row = game.object(id, { "crowd" })
		if row == nil then
			error("There is no object `" .. tostring(id) .. "`.", 0)
		end
		if row.values.crowd and row.values.crowd ~= "stop" and row.values.crowd ~= "none" then
			error("“" .. row.name .. "” is a crowd itself. Choose the thing they stop at.", 0)
		end
		change:field(id, "place", "stop")
		change:field(id, "share", args.share or 0.3)
		change:field(id, "act", args.does or "look")
		if args.stays then
			change:set(id, "crowd_stays", "vector", { args.stays[1], args.stays[2] })
		end
		table.insert(names, "“" .. row.name .. "”")
	end
	local crowds = game.crowds()
	change:apply("Living Crowds adds stops")
	local says = string.format("About %.0f in 100 people passing %s stop there.", (args.share or 0.3) * 100, table.concat(names, ", "))
	if #crowds == 0 then
		says ..= " There is no crowd to stop yet: add one round it."
	end
	return { says = says }
end
