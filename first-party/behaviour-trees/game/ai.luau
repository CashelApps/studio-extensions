-- The tree brain: thinks with its behaviour tree a few times a second and
-- moves the way it last decided on every tick between. The tree words,
-- the reader and the runner are the plugin's `trees` module, which the
-- Studio tools read trees with too.
local Trees = require(game.ReplicatedStorage["cashel-behaviour_trees-trees"])

function on_tick(self, dt)
	Trees.think(self, game.tick())
	Trees.step(self, dt)
end

function on_event(self, name, source)
	Trees.hear(self, name, source)
end
