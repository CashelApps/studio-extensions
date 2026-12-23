-- What the behaviours aboard a boat share: which boat it is, where its
-- parts are, who has the helm, and turning a place on it into a place in
-- the world. Part of the thin layer written for Cashel (boat.luau says
-- more); nothing here is a rule of the sea.

local Sails = require(game.ReplicatedStorage["cashel-boats_and_sea-sails"])
local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Damage = require(game.ReplicatedStorage["cashel-boats_and_sea-damage"])

local Aboard = {}

Aboard.BOAT = "cashel.boats_and_sea.boat"
Aboard.HULL = "cashel.boats_and_sea.hull"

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

-- The kilograms of water the engine floats the boat with.
function Aboard.flooded(self)
	return Aboard.get(self, "car.flooded") or 0
end

function Aboard.flood(self, kilograms)
	pcall(game.set, self, "car.flooded", kilograms)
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
		lever = f.lever, lean = f.lean, stands = f.stands, crew = f.crew, rig = d.rig, sail = d.sail, ship = ship,
	}
	game.keep(key, k)
	return k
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
-- metres, for `dt` seconds: a boat is a vehicle, which the engine turns
-- itself, so the push goes on the weight its keel part is, which the hull
-- is fixed to. A boat with no keel part sits level whatever is aboard.
function Aboard.lean(self, id, list, trim, dt, bow_x, bow_y, bow_z, right_x, right_y, right_z)
	if list == 0 and trim == 0 then
		return
	end
	local keel = Aboard.part_of(self, id, "keel")
	if keel then
		game.push_spin(keel, (bow_x * list - right_x * trim) * dt, (bow_y * list - right_y * trim) * dt, (bow_z * list - right_z * trim) * dt)
	end
end

-- Who has the helm, nil for nobody.
function Aboard.helm(self, id)
	local seat = Aboard.part_of(self, id, "helm")
	return seat and game.rider_of(seat)
end

return Aboard
