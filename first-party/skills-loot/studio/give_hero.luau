-- Makes a character of the game a hero or a foe of the book: levels, a
-- class, abilities, health, bars and a pack, whatever of them it lacks.
-- One that has them already has only the settings it was given changed.
local Change = require("./change")
local Giving = require("./giving")
local util = require("./util")

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	return Giving.hero(Change.open(), util.given(args.object) or util.given(handed.object), args)
end
