-- Loot and experience: what beating, opening or touching this gives.
local Loot = require(game.ReplicatedStorage["cashel-skills_loot-loot"])

function on_event(self, name, source)
	Loot.treasure_event(self, name, source)
end

function on_touch(self, other)
	Loot.treasure_event(self, "touched", other)
end
