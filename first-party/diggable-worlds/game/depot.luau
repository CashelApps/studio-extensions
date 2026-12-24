-- A depot: buys what a bag near it holds, and sells better tools and
-- bigger bags.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self)
	Digs.depot_tick(self)
end
