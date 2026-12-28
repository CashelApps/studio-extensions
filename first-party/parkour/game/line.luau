-- Keeps where a zipline's or a rail's two ends are, for the characters that
-- look for one.
local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])

function on_tick(self, dt)
  Parkour.line_tick(self)
end
