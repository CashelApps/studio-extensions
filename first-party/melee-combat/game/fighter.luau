-- A melee fighter. The rules of the fight are in `core.luau` and what
-- joins them to the game in `layer.luau`; this only hands each tick and
-- each word it hears on.
local Layer = require(game.ReplicatedStorage["cashel-melee_combat-layer"])

function on_tick(self, dt)
	Layer.tick(self, dt)
end

function on_event(self, name, source, note)
	Layer.hear(self, name, source, note)
end
