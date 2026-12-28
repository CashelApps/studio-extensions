-- The crew behaviour: put it on a player's character, and the boat it is
-- aboard knows it. It plugs holes and bails while it holds the work
-- action, and it carries its boat's readings for a screen to show
-- (`me.boats_crew.knots`), whoever the player is and whatever they board.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local KIND = "cashel.boats_and_sea.crew"
-- Who is aboard what is looked at this many ticks apart.
local EVERY = 6

-- The boat it is on: standing on its deck, in its cabin or in a seat, all
-- of which are inside the box of its hull and a little over it.
local function boat_under(self)
	local x, y, z = game.position_xyz(self)
	for _, boat in Aboard.near(x, y, z, 60, "boats_hull") do
		local k = Aboard.of(boat)
		local px, py, pz = game.position_xyz(boat)
		local lx, ly, lz = Aboard.unturned(x - px, y - py, z - pz, game.rotation(boat))
		if math.abs(lx) < k.beam * 0.5 + 0.4 and math.abs(lz) < k.length * 0.5 + 0.4 and ly > -k.depth * 0.5 and ly < k.depth * 0.5 + 5 then
			return boat
		end
	end
	return nil
end

-- Whether it has the boat's helm: a boat of the game's own has its
-- driver's seat wherever its maker put it.
local function steers(self, boat)
	if Aboard.has(boat, "boats_ship") then
		return Aboard.helm(boat, game.kind(boat)) == self
	end
	local seat = game.seat_of(self)
	return seat ~= nil and game.seat_kind(seat) == "driver"
end

-- How far a boat leans, degrees, starboard down.
local function heel_of(boat)
	local known = Aboard.get(boat, "boats_ship.heel")
	if known then
		return known
	end
	local qx, qy, qz, qw = game.rotation(boat)
	local _, right_y = Aboard.turned(1, 0, 0, qx, qy, qz, qw)
	local _, up = Aboard.turned(0, 1, 0, qx, qy, qz, qw)
	return math.deg(math.atan2(-right_y, up))
end

function on_tick(self, _dt)
	if (game.tick() + self) % EVERY ~= 0 then
		return
	end
	local was = game.get(self, "boats_crew.boat")
	local boat = boat_under(self) or 0
	if boat ~= was then
		if was > 0 then
			game.emit("boats_ashore", self)
		end
		if boat > 0 then
			game.emit("boats_aboard", self)
		end
		put(self, "boats_crew.boat", boat)
	end
	if boat == 0 then
		put(self, "boats_crew.working", false)
		put(self, "boats_crew.helm", false)
		return
	end
	local how, water = Aboard.get(boat, "boats_hull.state"), Aboard.get(boat, "boats_hull.water")
	local work = game.setting(self, "work_action", KIND)
	put(self, "boats_crew.helm", steers(self, boat))
	put(self, "boats_crew.working", Aboard.press(self, work) > 0.5 and (how > 0 or water > 0))
	put(self, "boats_crew.hull", how)
	put(self, "boats_crew.water", water)
	put(self, "boats_crew.sinks", Aboard.get(boat, "boats_hull.sinks"))
	local vx, _, vz = game.velocity_xyz(boat)
	put(self, "boats_crew.knots", Sea.knots(math.sqrt(vx * vx + vz * vz)))
	put(self, "boats_crew.heading", Aboard.heading(boat))
	put(self, "boats_crew.heel", heel_of(boat))
	local rigged = Aboard.of(boat).rig ~= "none"
	if rigged and Aboard.has(boat, "boats_ship") then
		put(self, "boats_crew.wind", Sea.knots(Aboard.get(boat, "boats_ship.wind")))
		put(self, "boats_crew.angle", Aboard.get(boat, "boats_ship.angle"))
		put(self, "boats_crew.boom", Aboard.get(boat, "boats_ship.boom"))
		put(self, "boats_crew.sail", Aboard.get(boat, "boats_ship.set"))
		put(self, "boats_crew.trim", Aboard.get(boat, "boats_ship.trim"))
	else
		local x, _, z = game.position_xyz(boat)
		local wind_x, wind_z = Aboard.wind(x, z)
		local felt, angle = Sea.apparent(wind_x, wind_z, vx, vz, Aboard.heading(boat))
		put(self, "boats_crew.wind", Sea.knots(felt))
		put(self, "boats_crew.angle", angle)
		put(self, "boats_crew.sail", -1)
	end
end
