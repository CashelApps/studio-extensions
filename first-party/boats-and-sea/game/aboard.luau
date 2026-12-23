-- What the behaviours aboard a boat share: which boat it is, where its
-- parts are, who has the helm, and turning a place on it into a place in
-- the world. Part of the thin layer written for Cashel (boat.luau says
-- more); nothing here is a rule of the sea.

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Sails = require(game.ReplicatedStorage["cashel-boats_and_sea-sails"])
local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Damage = require(game.ReplicatedStorage["cashel-boats_and_sea-damage"])

local Aboard = {}

Aboard.BOAT = "cashel.boats_and_sea.boat"
Aboard.HULL = "cashel.boats_and_sea.hull"

-- How a behaviour writes its own state. Spelt `game.set` in a script, a
-- field's name is one Cashel gives every player and scripted object of a
-- game that never attaches the behaviour, which would then look like boats.
Aboard.put = game.set

-- Whether an object keeps `component`, and one of its fields, for a
-- component the game may not have at all: false and nil then.
function Aboard.has(object, component)
	local known, has = pcall(game.has, object, component)
	return known and has
end

function Aboard.get(object, field)
	local known, value = pcall(game.get, object, field)
	return if known then value else nil
end

function Aboard.set(object, field, value)
	pcall(game.set, object, field, value)
end

-- How far a player presses an input action, 0 to 1: 0 for an action the
-- game doesn't have, so a game may leave any of them out.
function Aboard.press(player, action)
	if action == "" then
		return 0
	end
	local known, how_far = pcall(game.action_value, player, action)
	return if known then how_far else 0
end

-- Every object that keeps `component`, the first of them, and those near a
-- place: none when the game has no such component.
function Aboard.all(component)
	local known, all = pcall(game.objects, component)
	return if known then all else {}
end

function Aboard.first(component)
	local known, one = pcall(game.first_object, component)
	return if known then one else nil
end

function Aboard.near(x, y, z, reach, component)
	local known, all = pcall(game.nearby_xyz, x, y, z, reach, component)
	return if known then all else {}
end

-- The kilograms of water the engine floats the boat with.
function Aboard.flooded(self)
	return Aboard.get(self, "car.flooded") or 0
end

function Aboard.flood(self, kilograms)
	Aboard.set(self, "car.flooded", kilograms)
end

-- Turning by a quaternion, and back.
function Aboard.turned(x, y, z, qx, qy, qz, qw)
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end

function Aboard.unturned(x, y, z, qx, qy, qz, qw)
	return Aboard.turned(x, y, z, -qx, -qy, -qz, qw)
end

-- What this boat is: its design read, and the few figures it sails by,
-- worked out once for each design and kept with the game.
function Aboard.known(design)
	local key = "boats.known." .. Hulls.mark(design)
	local k = game.kept(key)
	if k then
		return k
	end
	local d = Hulls.read(design) or Hulls.make("sloop", {})
	local rig = Sails.RIGS[d.rig]
	local f = Hulls.facts(d, rig.high)
	local ship = Damage.ship(d, f.volume)
	k = {
		mass = f.mass, length = f.length, beam = f.beam, depth = f.depth, volume = f.volume, spare = f.spare, middle = f.middle,
		lever = f.lever, lean = f.lean, stands = f.stands, crew = f.crew, planing = f.planing, rig = d.rig, sail = d.sail, ship = ship,
	}
	game.keep(key, k)
	return k
end

-- What boat an object is, whoever built it: its Hull's or its Boat's own
-- words, or for a boat of the game's own a working boat of its size, which
-- its Hull measures once (`size` is that measure).
function Aboard.of(boat, size)
	local design = if Aboard.has(boat, "boats_hull") then game.setting(boat, "design", Aboard.HULL) else ""
	if design == "" and Aboard.has(boat, "boats_ship") then
		design = game.setting(boat, "design", Aboard.BOAT)
	end
	if design == "" then
		local key = "boats.own." .. Hulls.mark(game.kind(boat))
		design = game.kept(key)
		if size and not design then
			design = Hulls.write(Hulls.make("trawler", { length = math.max(size.X, size.Z), beam = math.min(size.X, size.Z), depth = size.Y }))
			game.keep(key, design)
		end
	end
	return Aboard.known(design or "trawler")
end

-- The wind at a place: the weather's gusts where a Weather plays, or else
-- the world's own steady wind.
function Aboard.wind(x, z)
	local wind_x, _, wind_z = game.wind()
	local sky = Aboard.first("boats_weather")
	if sky then
		local wind, from = Sea.from_vector(wind_x, wind_z)
		local strength, veer = Sea.gust(x, z, Aboard.get(sky, "boats_weather.blown"), from, Aboard.get(sky, "boats_weather.gusty"))
		wind_x, wind_z = Sea.vector(wind * strength, from + veer)
	end
	return wind_x, wind_z
end

-- The compass heading its bow points along.
function Aboard.heading(boat)
	local x, _, z = Aboard.turned(0, 0, -1, game.rotation(boat))
	return math.deg(math.atan2(x, -z)) % 360
end

-- The boat's own copy of one of its parts: the parts hang on it in the
-- scene under its id, and copies of a boat and of its parts come into play
-- together, in the same order.
function Aboard.part_of(self, id, name)
	local all = game.find_all(id .. "-" .. name)
	if #all < 2 then
		return all[1]
	end
	for i, boat in game.find_all(id) do
		if boat == self then
			return all[i]
		end
	end
	return nil
end

-- Leans the boat to starboard by `list` and its bow down by `trim`, newton
-- metres, for `dt` seconds, about level lines, so a lean never turns her
-- off her heading. `ahead_x`, `ahead_z` is the way she heads. A boat is a
-- vehicle, which the engine turns itself, so the push goes on the weight its
-- keel part is, which the hull is fixed to. A boat with no keel part sits
-- level whatever is aboard.
function Aboard.lean(self, id, list, trim, dt, ahead_x, ahead_z)
	if list == 0 and trim == 0 then
		return
	end
	local keel = Aboard.part_of(self, id, "keel")
	if keel then
		game.push_spin(keel, (ahead_x * list + ahead_z * trim) * dt, 0, (ahead_z * list - ahead_x * trim) * dt)
	end
end

-- Who has the helm, nil for nobody.
function Aboard.helm(self, id)
	local seat = Aboard.part_of(self, id, "helm")
	return seat and game.rider_of(seat)
end

return Aboard
