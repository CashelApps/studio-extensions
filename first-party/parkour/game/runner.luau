-- Moves a character with parkour each step. The rules are in `moves`, and
-- `engine` runs them on a Cashel character.
local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])

function on_tick(self, dt)
  Parkour.tick(self, dt)
end
