-- A flat game's mine: a wall of cells in layers with ore in it, shown as
-- far as it has been dug.
local Mines = require(game.ReplicatedStorage["cashel-diggable_worlds-mines"])

function on_tick(self)
	Mines.tick(self)
end

function on_event(self, name)
	if name == "dig_mine_opened" then
		Mines.opened(self, game.event_data())
	end
end
