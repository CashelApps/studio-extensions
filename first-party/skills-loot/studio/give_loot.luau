-- Gives an object a loot table and its experience: a foe when it is
-- beaten, a chest when it is opened, a coin or a shrine when it is touched.
local Change = require("./change")
local Giving = require("./giving")
local util = require("./util")

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	return Giving.loot(Change.open(), util.given(args.object) or util.given(handed.object), args)
end
