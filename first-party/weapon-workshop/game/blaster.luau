-- The weapon of a flat game.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_tick(self, dt)
	Workshop.blaster_tick(self, dt)
end
