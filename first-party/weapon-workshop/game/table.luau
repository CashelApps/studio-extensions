-- A bench players open the workshop at.
local Workshop = require(game.ReplicatedStorage["cashel-weapon_workshop-workshop"])

function on_tick(self)
	Workshop.bench_tick(self)
end
