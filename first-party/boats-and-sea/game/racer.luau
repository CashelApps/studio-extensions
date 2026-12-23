-- The racer behaviour: put it on a player's character beside its Crew, and
-- it carries how the boat they are aboard is doing in the race, for the
-- game's screens to show (`me.boats_race.place`): place, lap, the clock and
-- where the next mark is.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local RACE = "cashel.boats_and_sea.race"
local EVERY = 6

local function standing(self)
	local race = Aboard.first("boats_course")
	put(self, "boats_race.waits", race ~= nil and Aboard.get(race, "boats_course.waiting") == true)
	if not race or not Aboard.has(self, "boats_crew") then
		return nil
	end
	local racers = game.kept("boats.race." .. race)
	local boat = Aboard.get(self, "boats_crew.boat")
	for _, racer in racers or {} do
		if racer.boat == boat then
			return race, racer, #racers
		end
	end
	return nil
end

function on_tick(self, _dt)
	if (game.tick() + self) % EVERY ~= 0 then
		return
	end
	local race, mine, count = standing(self)
	put(self, "boats_race.racing", race ~= nil)
	if not race then
		return
	end
	local laps = game.setting(race, "laps", RACE)
	local clock = (game.tick() - Aboard.get(race, "boats_course.began")) / game.tick_rate() - game.setting(race, "countdown", RACE)
	put(self, "boats_race.place", mine.place)
	put(self, "boats_race.boats", count)
	put(self, "boats_race.lap", if laps > 0 then math.min(mine.lap + 1, laps) else mine.lap + 1)
	put(self, "boats_race.laps", laps)
	put(self, "boats_race.clock", if mine.done >= 0 then mine.done else math.max(clock, 0))
	put(self, "boats_race.best", mine.best)
	put(self, "boats_race.starts_in", math.clamp(-clock, 0, 600))
	put(self, "boats_race.finished", mine.done >= 0)
	put(self, "boats_race.mark", mine.mark)
	-- The marks are the race's own objects, so a mark that moves is followed.
	local at = 0
	for word in string.gmatch(game.setting(race, "marks", RACE), "[^,]+") do
		at += 1
		if at == mine.mark then
			local mark = game.find_all(string.match(word, "^%s*(.-)%s*$"))[1]
			if mark then
				local x, _, z = game.position_xyz(self)
				local mx, _, mz = game.position_xyz(mark)
				local dx, dz = mx - x, mz - z
				put(self, "boats_race.metres", math.min(math.sqrt(dx * dx + dz * dz), 1000000))
				put(self, "boats_race.bearing", Sea.turn(math.deg(math.atan2(dx, -dz)) - Aboard.heading(mine.boat)))
			end
		end
	end
end
