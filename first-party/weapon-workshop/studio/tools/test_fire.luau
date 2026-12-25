-- Stands what a page has open near the player's start with a target beside it,
-- marked where its shots land when the trigger is held: how it kicks and
-- strays, seen before any of it is saved. Played, it fires them one by one.

local showing = require("../showing")

function run(input)
	return showing.run(input.arguments or {}, true, input.handed ~= nil and input.handed.trying == true)
end
