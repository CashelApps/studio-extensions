-- Level and stats: whatever carries this has a level, experience, stats, a
-- class and skills, all by the game's book.
local Heroes = require(game.ReplicatedStorage["cashel-skills_loot-heroes"])

function on_tick(self)
	Heroes.tick(self)
end

function on_event(self, name, _, note)
	if name == "damaged" then
		Heroes.hurt(self, tonumber(note))
	end
end
