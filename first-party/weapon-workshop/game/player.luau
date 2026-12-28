-- A player who opens the workshop, owns parts and aims down sights.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_tick(self, dt)
	Workshop.player_tick(self, dt)
end
