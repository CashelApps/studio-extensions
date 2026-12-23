-- The race behaviour: put it on one object, such as the start line. It
-- counts the boats down, follows each one round the marks in order, and
-- knows who is ahead (course.luau has the rules). Boats the game sails wait
-- for the start, and a player's Racer shows how theirs is doing.

local Course = require(game.ReplicatedStorage["cashel-boats_and_sea-course"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local KIND = "cashel.boats_and_sea.race"
-- The boats are looked at this many ticks apart.
local EVERY = 6

-- The objects the words name, in order: ids, split by commas.
local function named(words)
	local out = {}
	for word in string.gmatch(words, "[^,]+") do
		local name = string.match(word, "^%s*(.-)%s*$")
		local known, all = pcall(game.find_all, name)
		for _, one in if known then all else {} do
			table.insert(out, one)
		end
	end
	return out
end

local function marks_of(self)
	local out = {}
	for _, mark in named(game.setting(self, "marks", KIND)) do
		local x, _, z = game.position_xyz(mark)
		table.insert(out, { x = x, z = z })
	end
	return out
end

-- The boats racing: those the setting names, or every boat there is.
local function boats_of(self)
	local words = game.setting(self, "boats", KIND)
	if words ~= "" then
		return named(words)
	end
	return Aboard.all("boats_ship")
end

local function key(self)
	return "boats.race." .. self
end

local function hold(boats, held)
	for _, boat in boats do
		if Aboard.has(boat, "boats_skipper") then
			Aboard.set(boat, "boats_skipper.held", held)
		end
	end
end

-- Whether the start still waits for a player: until one has the helm of a
-- boat in the race that the game doesn't sail itself.
local function waits(self, boats)
	if not game.setting(self, "waits", KIND) then
		return false
	end
	local open = {}
	for _, boat in boats do
		if not Aboard.has(boat, "boats_skipper") then
			open[boat] = true
		end
	end
	local people = Aboard.all("boats_crew")
	if next(open) == nil or #people == 0 then
		return false
	end
	for _, one in people do
		if Aboard.get(one, "boats_crew.helm") and open[Aboard.get(one, "boats_crew.boat")] then
			return false
		end
	end
	return true
end

local function begin(self)
	local racers = {}
	local boats = boats_of(self)
	for _, boat in boats do
		local x, _, z = game.position_xyz(boat)
		local racer = Course.racer()
		racer.boat, racer.x, racer.z = boat, x, z
		table.insert(racers, racer)
	end
	game.keep(key(self), racers)
	put(self, "boats_course.began", game.tick())
	put(self, "boats_course.running", false)
	put(self, "boats_course.over", false)
	put(self, "boats_course.home", 0)
	hold(boats, true)
	for _, boat in boats do
		if Aboard.has(boat, "boats_skipper") then
			Aboard.set(boat, "boats_skipper.mark", 0)
			Aboard.set(boat, "boats_skipper.lap", 0)
		end
	end
end

function on_tick(self, _dt)
	if game.tick() % EVERY ~= 0 then
		return
	end
	if game.get(self, "boats_course.began") < 0 then
		local boats = boats_of(self)
		if waits(self, boats) then
			if not game.get(self, "boats_course.waiting") then
				put(self, "boats_course.waiting", true)
				hold(boats, true)
			end
			return
		end
		put(self, "boats_course.waiting", false)
		begin(self)
	end
	local racers = game.kept(key(self))
	if not racers then
		return
	end
	local clock = (game.tick() - game.get(self, "boats_course.began")) / game.tick_rate() - game.setting(self, "countdown", KIND)
	local marks, laps = marks_of(self), game.setting(self, "laps", KIND)
	if clock < 0 or #marks == 0 then
		put(self, "boats_course.starts_in", math.max(-clock, 0))
		Course.places(racers)
		game.keep(key(self), racers)
		return
	end
	if not game.get(self, "boats_course.running") then
		put(self, "boats_course.running", true)
		put(self, "boats_course.starts_in", 0)
		local boats = {}
		for _, racer in racers do
			table.insert(boats, racer.boat)
		end
		hold(boats, false)
		game.emit_with("boats_race_start", { boats = #racers }, self)
	end
	local reach = game.setting(self, "reach", KIND)
	local happened, home = {}, 0
	for i = #racers, 1, -1 do
		local racer = racers[i]
		if not game.exists(racer.boat) then
			table.remove(racers, i)
			continue
		end
		local x, _, z = game.position_xyz(racer.boat)
		local what = Course.step(racer, marks, laps, reach, racer.x, racer.z, x, z, clock)
		racer.x, racer.z = x, z
		if what then
			table.insert(happened, { racer, what })
		end
		if racer.done >= 0 then
			home += 1
		end
	end
	Course.places(racers)
	for _, one in happened do
		local racer, what = one[1], one[2]
		game.emit_with(
			if what == "finish" then "boats_race_finish" elseif what == "lap" then "boats_race_lap" else "boats_race_mark",
			{ place = racer.place, lap = racer.lap, seconds = math.floor(clock * 100) / 100 },
			racer.boat
		)
	end
	put(self, "boats_course.home", home)
	if home == #racers and #racers > 0 and not game.get(self, "boats_course.over") then
		put(self, "boats_course.over", true)
		game.emit("boats_race_over", self)
	end
	game.keep(key(self), racers)
end

function on_event(self, name)
	if name == "boats_restart" then
		begin(self)
	end
end
