-- Runs a huge battle from one object: ten times a second the battle's rules
-- decide who fights, falls, breaks and rallies, and every tick between the
-- regiments move on. The rules are in the core module, the reading and
-- writing of the game's shared state in the field module.
local Field = require(game.ReplicatedStorage["cashel-huge_battles-field"])

function on_tick(self, dt)
	Field.tick(self, dt)
end
