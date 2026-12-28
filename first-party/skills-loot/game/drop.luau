-- Loot drop: an item whose amount, rarity, damage and affixes are rolled as it
-- drops, and which shows how rare it is.
local Loot = require(game.ReplicatedStorage["cashel-skills_loot-loot"])

function on_event(self, name)
	if name == "tween_rpg_drop_landed" then
		Loot.landed(self)
	end
end
