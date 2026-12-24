-- A digger: whoever or whatever digs. A player with a pick, a drill truck,
-- a mole, a mining drone. What it digs, and how fast, is the game's dig
-- rules'; what this one does with its keys is its settings.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self, dt)
	Digs.digger_tick(self, dt)
end

function on_show(objects)
	Digs.show(objects)
end
