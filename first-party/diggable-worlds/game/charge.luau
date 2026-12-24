-- A charge: burns down, then blasts the ground round it away.
local Blasts = require(game.ReplicatedStorage["cashel-diggable_worlds-blasts"])

function on_tick(self, dt)
	Blasts.tick(self, dt)
end
