-- A part's copy: it hangs on its weapon until it comes off.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_tick(self)
	Workshop.part_tick(self, script.Parent)
end
