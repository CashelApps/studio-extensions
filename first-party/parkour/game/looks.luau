-- How a character's parkour looks and sounds: see `show`.
local Show = require(game.ReplicatedStorage["cashel-parkour-show"])

function on_tick(self, dt)
  Show.tick(self, dt)
end

function on_event(self, name)
  Show.heard(self, name)
end

function on_show(objects, dt)
  Show.draw(objects, dt)
end
