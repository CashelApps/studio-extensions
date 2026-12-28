-- Plays a fight many times on paper against a player of a chosen skill, and
-- says how it tends to go.
local Game = require("./game")
local Practice = require("./practice")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	-- What the person changed in the window counts before it is saved.
	local _, book, kept = Window.drafted(input)
	local id = Window.fight(book, args.fight)
	local cast, none = Practice.cast(book, id)
	if not cast then
		error(none, 0)
	end
	local out = Practice.report(book, id, cast, Window.player(Game.look()), args.runs, Practice.MOST)
	out.unsaved = #kept > 0
	return out
end
