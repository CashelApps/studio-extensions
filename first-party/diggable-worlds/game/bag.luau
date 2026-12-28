-- A bag: how much of what is dug something carries, and its money.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self)
	Digs.bag_tick(self)
end
