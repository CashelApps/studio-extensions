-- A charge: burns down, then blasts the ground round it away.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self, dt)
	Digs.charge_tick(self, dt)
end
