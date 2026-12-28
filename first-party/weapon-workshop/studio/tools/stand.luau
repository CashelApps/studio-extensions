-- Stands one weapon near the player's start with its parts and finish on:
-- the page's picture of what is being made, and a showpiece when it is kept.
-- What a person moves or turns on it becomes where that slot's part goes.

local showing = require("../showing")

function run(input)
	return showing.run(input.arguments or {}, false, input.handed ~= nil and input.handed.trying == true)
end
