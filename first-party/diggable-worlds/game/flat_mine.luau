-- A flat game's mine: a wall of cells in layers with ore in it, shown as
-- far as it has been dug.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

function on_tick(self)
	Digs.mine_tick(self)
end

function on_event(self, name)
	if name == "dig_mine_opened" then
		Digs.mine_opened(self, game.event_data())
	end
end
