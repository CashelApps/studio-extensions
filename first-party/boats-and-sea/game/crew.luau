-- The crew behaviour: put it on a player's character, and the boat it is
-- aboard knows it. It plugs holes and bails while it holds the work
-- action, and it carries its boat's readings for a screen to show
-- (`me.boats_crew.knots`), whoever the player is and whatever they board.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])

local KIND = "cashel.boats_and_sea.crew"
-- Who is aboard what is looked at this many ticks apart.
local EVERY = 6

-- The boat it is on: standing on its deck, in its cabin or in a seat, all
-- of which are inside the box of its hull and a little over it.
local function boat_under(self)
	local x, y, z = game.position_xyz(self)
	for _, boat in game.nearby_xyz(x, y, z, 60, "boats_hull") do
		local k = Aboard.of(boat)
		local px, py, pz = game.position_xyz(boat)
		local lx, ly, lz = Aboard.unturned(x - px, y - py, z - pz, game.rotation(boat))
		if math.abs(lx) < k.beam * 0.5 + 0.4 and math.abs(lz) < k.length * 0.5 + 0.4 and ly > -k.depth * 0.5 and ly < k.depth * 0.5 + 5 then
			return boat
		end
	end
	return nil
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
		game.set(self, "boats_crew.boat", boat)
	end
	if boat == 0 then
		game.set(self, "boats_crew.working", false)
		game.set(self, "boats_crew.helm", false)
		return
	end
	local how, water = game.get(boat, "boats_hull.state"), game.get(boat, "boats_hull.water")
	local work = game.setting(self, "work_action", KIND)
	game.set(self, "boats_crew.helm", Aboard.helm(boat, game.kind(boat)) == self)
	game.set(self, "boats_crew.working", work ~= "" and game.held(self, work) and (how > 0 or water > 0))
	game.set(self, "boats_crew.hull", how)
	game.set(self, "boats_crew.water", water)
	game.set(self, "boats_crew.sinks", game.get(boat, "boats_hull.sinks"))
	local vx, _, vz = game.velocity_xyz(boat)
	game.set(self, "boats_crew.knots", Sea.knots(math.sqrt(vx * vx + vz * vz)))
	game.set(self, "boats_crew.heading", Aboard.heading(boat))
	local rigged = Aboard.of(boat).rig ~= "none"
	if rigged and Aboard.has(boat, "boats_ship") then
		game.set(self, "boats_crew.wind", Sea.knots(game.get(boat, "boats_ship.wind")))
		game.set(self, "boats_crew.angle", game.get(boat, "boats_ship.angle"))
		game.set(self, "boats_crew.heel", game.get(boat, "boats_ship.heel"))
		game.set(self, "boats_crew.boom", game.get(boat, "boats_ship.boom"))
		game.set(self, "boats_crew.sail", game.get(boat, "boats_ship.set"))
		game.set(self, "boats_crew.trim", game.get(boat, "boats_ship.trim"))
	else
		local x, _, z = game.position_xyz(boat)
		local wind_x, wind_z = Aboard.wind(x, z)
		local felt, angle = Sea.apparent(wind_x, wind_z, vx, vz, Aboard.heading(boat))
		game.set(self, "boats_crew.wind", Sea.knots(felt))
		game.set(self, "boats_crew.angle", angle)
		game.set(self, "boats_crew.sail", -1)
	end
end
