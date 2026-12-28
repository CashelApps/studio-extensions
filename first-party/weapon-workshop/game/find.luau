-- A part or a finish to find in the world.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_touch(self, other)
	if Workshop.found(self, other) and game.setting(self, "goes") then
		game.despawn(self)
	end
end
