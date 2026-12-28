-- Ability strike: something an ability put in the world, a shot that flies
-- until it hits or an area that strikes whoever stands in it.
local Casting = require(game.ReplicatedStorage["cashel-skills_loot-casting"])

function on_tick(self, dt)
	Casting.strike_tick(self, dt)
end
