-- Passing look: a ring, flash, bolt or beam that is only seen, and leaves
-- play when its moment is over.
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])

function on_event(self, name)
	if name == "tween_rpg_look_done" then
		Looks.done(self)
	end
end
