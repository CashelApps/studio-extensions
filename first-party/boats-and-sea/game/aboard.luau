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

local function answer(known, ...)
	if known then
		return ...
	end
	return nil
end

function Aboard.get(object, field)
	return answer(pcall(game.get, object, field))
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

-- The objects the words name, in order, split by commas: every copy of an
-- id, or the first object of a name. Words that name nothing add nothing.
function Aboard.named(words)
	local out = {}
	for word in string.gmatch(words, "[^,]+") do
		local name = string.match(word, "^%s*(.-)%s*$")
		local known, all = pcall(game.find_all, name)
		if known and #all > 0 then
			for _, one in all do
				table.insert(out, one)
			end
		elseif name ~= "" then
			table.insert(out, workspace:FindFirstChild(name))
		end
	end
	return out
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

-- Keeps `value` with the game, or carries on without: a game may have
-- filled its own room for what it keeps.
function Aboard.keep(key, value)
	pcall(game.keep, key, value)
end

-- What a design comes to, worked out once and kept with the game as a line
-- of these numbers and its rig: read back, a line costs a fraction of what
-- a table does.
local FIGURES = { "length", "beam", "depth", "mass", "volume", "spare", "middle", "lever", "stands", "crew", "planing", "sail", "holds", "each", "walls", "open", "pump" }

local function remember(design, d, f)
	local ship = Damage.ship(d, f.volume)
	local k, words = {}, {}
	for i, name in FIGURES do
		k[name] = ship[name] or f[name] or d[name]
		words[i] = string.format("%.9g", k[name])
	end
	k.rig = d.rig
	table.insert(words, d.rig)
	Aboard.keep("boats.known." .. Hulls.mark(design), table.concat(words, " "))
	return k
end

function Aboard.known(design)
	local line = game.kept("boats.known." .. Hulls.mark(design))
	local k = {}
	if line then
		local words = string.split(line, " ")
		for i, name in FIGURES do
			k[name] = tonumber(words[i])
		end
		k.rig = words[#FIGURES + 1]
		return k
	end
	local d = Hulls.read(design) or Hulls.make("sloop", {})
	return remember(design, d, Hulls.facts(d, Sails.RIGS[d.rig].high))
end

-- How big a boat of the game's own is: its length, beam and depth, met by
-- rays at it from either side, so a model whose parts are blocks of their
-- own is measured by what it floats on.
local function measure(boat)
	local turned = Aboard.turned
	local px, py, pz = game.position_xyz(boat)
	local qx, qy, qz, qw = game.rotation(boat)
	local far = 200
	-- Where the shape begins and ends along one of the boat's own ways,
	-- through a point on it.
	local function across(x, y, z, wx, wy, wz)
		local ox, oy, oz = turned(x, y, z, qx, qy, qz, qw)
		local dx, dy, dz = turned(wx * far, wy * far, wz * far, qx, qy, qz, qw)
		ox, oy, oz = ox + px, oy + py, oz + pz
		local _, _, _, _, _, _, _, from = game.cast_ray(ox - dx, oy - dy, oz - dz, dx * 2, dy * 2, dz * 2, { boat }, true)
		local _, _, _, _, _, _, _, to = game.cast_ray(ox + dx, oy + dy, oz + dz, -dx * 2, -dy * 2, -dz * 2, { boat }, true)
		if not from or not to then
			return nil
		end
		return from - far, far - to
	end
	local bottom, top = across(0, 0, 0, 0, 1, 0)
	if not bottom then
		return nil
	end
	local middle = (bottom + top) / 2
	local port, starboard = across(0, middle, 0, 1, 0, 0)
	local bow, stern = across(0, middle, 0, 0, 0, 1)
	if not port or not bow then
		return nil
	end
	local wide, long = starboard - port, stern - bow
	return math.max(wide, long), math.min(wide, long), top - bottom
end

-- The design an object is a boat of, whoever built it: its Hull's or its
-- Boat's own words, or for a boat of the game's own a working boat of its
-- size and weight, which its Hull measures once (`measured`: the object it
-- is).
function Aboard.design(boat, measured)
	local design = if Aboard.has(boat, "boats_hull") then game.setting(boat, "design", Aboard.HULL) else ""
	if design == "" and Aboard.has(boat, "boats_ship") then
		design = game.setting(boat, "design", Aboard.BOAT)
	end
	if design == "" then
		local key = "boats.own." .. Hulls.mark(game.kind(boat))
		design = game.kept(key)
		if measured and not design then
			local long, beam, depth = measure(boat)
			if not long then
				local size = measured.Size
				long, beam, depth = math.max(size.X, size.Z), math.min(size.X, size.Z), size.Y
			end
			local mass = game.mass(boat)
			-- Flat, as the shapes such boats float by fill their box.
			local d = Hulls.make("trawler", { shape = "flat", length = long, beam = beam, depth = depth, weight = if mass > 0 then mass else nil })
			design = string.format("trawler, shape flat, length %s, beam %s, depth %s, weight %s", Hulls.tidy(d.length), Hulls.tidy(d.beam), Hulls.tidy(d.depth), Hulls.tidy(d.weight))
			-- She has no sails to work out, only how much she holds.
			local volume = Hulls.volume(d)
			remember(design, d, {
				mass = d.weight, volume = volume, spare = volume * 1000 - d.weight,
				middle = d.weight / (1000 * d.length * d.beam) - d.depth / 2,
				lever = 0, stands = 0, crew = 0, planing = 0,
			})
			Aboard.keep(key, design)
		end
	end
	return design or "trawler"
end

-- How long, wide, deep and heavy a boat is, and its rig: from its own state,
-- which its Hull and its Boat fill as it comes into play, or else from its
-- design.
function Aboard.of(boat)
	if Aboard.has(boat, "boats_hull") then
		local length, beam = Aboard.get(boat, "boats_hull.size")
		if length > 0 then
			local rig = 1
			if Aboard.has(boat, "boats_ship") then
				rig = select(2, Aboard.get(boat, "boats_ship.goes"))
			end
			if rig > 0 then
				local depth, mass = Aboard.get(boat, "boats_hull.deep")
				return { length = length, beam = beam, depth = depth, mass = mass, rig = Sails.NAMES[rig] }
			end
		end
	end
	return Aboard.known(Aboard.design(boat))
end

-- The object whose Weather plays, or nil: it says so itself as it begins,
-- as asking a game that has none for one takes it long.
function Aboard.sky()
	local sky = game.kept("boats.sky")
	return if sky and Aboard.has(sky, "boats_weather") then sky else nil
end

-- The wind at a place: the weather's gusts where a Weather plays, or else
-- the world's own steady wind.
function Aboard.wind(x, z)
	local wind_x, _, wind_z = game.wind()
	local sky = Aboard.sky()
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

-- The boat's own copy of one of its parts, or nil: the parts hang on it in
-- the scene under its id, and copies of a boat and of its parts come into
-- play together, in the same order.
function Aboard.part_of(self, id, name)
	-- A boat of the game's own has none of them.
	local known, all = pcall(game.find_all, id .. "-" .. name)
	if not known then
		return nil
	elseif #all < 2 then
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
-- off her heading; `turn`, when given, does, to port above 0. `ahead_x`,
-- `ahead_z` is the way she heads. A boat is a
-- vehicle, which the engine turns itself, so the push goes on the weight its
-- keel part is, which the hull is fixed to, a ship's in several goes as one
-- has a most. A boat with no keel part sits level whatever is aboard.
local MOST, GOES = 1000000, 64
function Aboard.lean(self, id, list, trim, dt, ahead_x, ahead_z, turn)
	local y = (turn or 0) * dt
	if list == 0 and trim == 0 and y == 0 then
		return
	end
	local keel = Aboard.part_of(self, id, "keel")
	if keel then
		local x, z = (ahead_x * list + ahead_z * trim) * dt, (ahead_z * list - ahead_x * trim) * dt
		local goes = math.max(math.ceil(math.max(math.abs(x), math.abs(y), math.abs(z)) / MOST), 1)
		for _ = 1, math.min(goes, GOES) do
			game.push_spin(keel, x / goes, y / goes, z / goes)
		end
	end
end

-- Who has the helm, nil for nobody.
function Aboard.helm(self, id)
	local seat = Aboard.part_of(self, id, "helm")
	return seat and game.rider_of(seat)
end

return Aboard
