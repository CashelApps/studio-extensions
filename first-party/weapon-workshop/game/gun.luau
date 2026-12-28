-- A weapon object that wears its build's parts, finish and stats.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_tick(self)
	Workshop.gun_tick(self, script.Parent)
end
