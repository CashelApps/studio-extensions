-- A deposit: an ore rock, a crystal or a cell of a flat mine, dug a bite
-- at a time.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_event(self, name)
	if name == "dig_deposit_bite" then
		Digs.deposit_hit(self)
	end
end
