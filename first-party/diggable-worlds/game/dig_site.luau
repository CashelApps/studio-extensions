-- The game's dig rules: which grounds there are and what digging them
-- gives, the tools and the bags. One object holds them for the whole game.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self)
	Digs.site_tick(self)
end
