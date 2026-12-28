-- Abilities: a character that uses what its skills and class teach, by its
-- player's keys or by itself.
local Casting = require(game.ReplicatedStorage["cashel-skills_loot-casting"])

function on_tick(self, dt)
	Casting.tick(self, dt)
end
