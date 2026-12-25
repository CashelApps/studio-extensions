-- Make people: builds a few different people as templates, for a crowd to
-- be made of until the game has its own: out of plain shapes in a 3D game,
-- and drawn on one sheet of pictures in a 2D one.

local game = require("./cashel/game")
local people = require("./core/people")

function run(input)
	local args = input.arguments or {}
	local crowds, by_id = game.crowds()
	local crowd = args.crowd and args.crowd ~= "" and by_id[args.crowd] or nil
	if args.crowd and args.crowd ~= "" and crowd == nil then
		error("`" .. tostring(args.crowd) .. "` isn't a crowd.", 0)
	end
	local persons = people.make(args.how_many_kinds or 6, game.style(args.style), args.palette, args.colours)
	local change = game.changes()
	local looks = change:people(persons, game.scene(crowd))
	local wearing = 0
	for _, one in ipairs(if crowd then { crowd } else crowds) do
		-- Without a crowd named, only the ones nobody is in yet.
		if crowd or #one.looks == 0 then
			change:looks(one.id, looks)
			wearing += 1
		end
	end
	change:apply("Living Crowds makes people")
	local ids = {}
	for _, look in ipairs(looks) do
		table.insert(ids, look.id)
	end
	local says = if #persons == 1 then "Made 1 person." else string.format("Made %d different people.", #persons)
	if crowd then
		says ..= " “" .. crowd.name .. "” is made of them now."
	elseif wearing > 0 then
		says ..= if wearing == 1 then " The crowd with nobody in it is made of them now." else string.format(" %d crowds with nobody in them are made of them now.", wearing)
	else
		says ..= " Add them to a crowd under People."
	end
	return { says = says, looks = ids }
end
