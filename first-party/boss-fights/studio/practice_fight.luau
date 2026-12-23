-- Plays a fight many times on paper against a player of a chosen skill, and
-- says how it tends to go.
local Game = require("./game")
local Practice = require("./practice")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local found = Game.book()
	local id = Window.fight(found.book, args.fight)
	return Practice.report(Game.look(), found.book, id, args)
end
