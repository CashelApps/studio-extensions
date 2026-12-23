-- Boats as data: a catalogue of real kinds, one line of plain words for
-- any boat made from them, and what that boat will do on the water (how
-- deep it sits, how it stands up to a lean, how fast it goes).
--
-- Plain rules and numbers in metres, seconds and kilograms, touching no
-- game. A boat's floating is worked out from the same few solid boxes the
-- game floats it by, each cut into eight floats, so the figures the
-- Dockyard shows are the ones the boat has in play, and any engine that
-- floats bodies by points can use them.
--
-- A boat's own space: x to starboard, y up, z astern (its bow faces -z),
-- from the middle of its hull. The deck is at depth / 2 and the bottom of
-- the hull at -depth / 2.
--
-- A design in words is a kind from the catalogue and what is different:
--
--   sloop, length 12, paint #803020, sail 90
--
-- What isn't said follows the size: a longer sloop is wider, heavier and
-- carries more sail, in the same proportions.

local Hulls = {}

local WATER = 1000
local GRAVITY = 9.81
Hulls.WATER = WATER
Hulls.GRAVITY = GRAVITY

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

-- Hull shapes: the solid box the game floats each by, as shares of the
-- hull's length, beam and depth (a round hull holds less than its box),
-- the share of the beam its deck spans where the sides flare out over that
-- box (`rail`), how hard the water drags it, how well it grips sideways,
-- and whether it can rise onto the water at speed.
local SHAPES = {
	round = { label = "Round", about = "Eases through waves and rolls gently. Yachts, fishing boats, old ships.", long = 0.86, wide = 0.7, low = 0.88, rail = 0.94, drag = 0.01, grip = 0.9 },
	vee = { label = "Deep V", about = "Cuts through chop and rises onto the water at speed. Speedboats, patrol boats.", long = 0.92, wide = 0.76, low = 0.86, rail = 0.94, drag = 0.022, grip = 0.7, planes = true },
	flat = { label = "Flat", about = "Steady, roomy and shallow. Punts, skiffs, barges.", long = 0.95, wide = 0.95, low = 1, drag = 0.02, grip = 0.45, planes = true },
	raft = { label = "Raft", about = "A floating platform of logs or drums. Slow and very hard to tip.", long = 1, wide = 1, low = 1, drag = 0.09, grip = 0.25 },
	twin = { label = "Two hulls", about = "Wide, fast and nearly level. Catamarans and ferries.", long = 0.92, wide = 1, low = 0.92, drag = 0.009, grip = 0.9 },
	tri = { label = "Hull and outriggers", about = "A slim hull held up by a float each side. Outrigger canoes, trimarans.", long = 0.92, wide = 1, low = 0.9, drag = 0.009, grip = 0.9 },
}
Hulls.SHAPES = SHAPES
Hulls.SHAPE_NAMES = { "round", "vee", "flat", "raft", "twin", "tri" }

-- What stands on the deck: its share of the length and beam, its height in
-- metres for a boat 10 m long, and where its middle is along the hull
-- (-0.5 the bow, 0.5 the stern).
local TOPS = {
	open = { label = "Open" },
	cuddy = { label = "Small cabin forward", long = 0.26, wide = 0.62, high = 0.55, at = -0.14 },
	cabin = { label = "Low cabin", long = 0.38, wide = 0.58, high = 0.6, at = -0.06 },
	wheelhouse = { label = "Wheelhouse", long = 0.22, wide = 0.56, high = 1.9, at = 0.04 },
	bridge = { label = "Deckhouse and bridge", long = 0.36, wide = 0.68, high = 2.4, at = 0 },
	castle = { label = "Raised stern", long = 0.24, wide = 0.78, high = 1, at = 0.36 },
	sealed = { label = "Sealed cabin", long = 0.5, wide = 0.7, high = 1.9, at = 0.02 },
}
Hulls.TOPS = TOPS
Hulls.TOP_NAMES = { "open", "cuddy", "cabin", "wheelhouse", "bridge", "castle", "sealed" }

local MOTORS = {
	none = { label = "None" },
	oars = { label = "Oars" },
	outboard = { label = "Outboard motor" },
	inboard = { label = "Engine and propeller" },
	jet = { label = "Water jet" },
}
Hulls.MOTORS = MOTORS
Hulls.MOTOR_NAMES = { "none", "oars", "outboard", "inboard", "jet" }

export type Design = {
	kind: string,
	shape: string,
	length: number,
	beam: number,
	depth: number,
	weight: number,
	keel: number,
	ballast: number,
	crew: number,
	rig: string,
	sail: number,
	mast: number,
	masts: number,
	motor: string,
	power: number,
	planing: number,
	rudder: number,
	holds: number,
	walls: number,
	pump: number,
	cabin_at: number, -- from the middle, hundredths of the length, aft above 0
	top: string,
	paint: string,
	stripe: string,
	deck: string,
	cloth: string,
}

-- Every number a design has: its label, unit, range, and how it follows
-- the boat's size when it isn't said (`grows`: with the length, its root,
-- the area, or the weight).
local FIELDS = {
	{ key = "length", label = "Length", unit = "m", least = 1.5, most = 90, step = 0.1 },
	{ key = "beam", label = "Beam", unit = "m", least = 0.5, most = 30, step = 0.05, grows = "length" },
	{ key = "depth", label = "Hull depth", unit = "m", least = 0.2, most = 14, step = 0.05, grows = "length" },
	{ key = "weight", label = "Weight", unit = "kg", least = 30, most = 9000000, step = 10, grows = "bulk" },
	{ key = "keel", label = "Keel below the hull", unit = "m", least = 0, most = 8, step = 0.05, grows = "length" },
	{ key = "ballast", label = "Weight in the keel", unit = "%", least = 0, most = 70, step = 1 },
	{ key = "crew", label = "Crew who lean out", unit = "kg", least = 0, most = 2000, step = 5 },
	{ key = "sail", label = "Sail area", unit = "m²", least = 0, most = 3000, step = 1, grows = "area" },
	{ key = "mast", label = "Mast height", unit = "m", least = 0, most = 70, step = 0.1, grows = "length" },
	{ key = "masts", label = "Masts", unit = "", least = 1, most = 3, step = 1 },
	{ key = "power", label = "Motor power", unit = "kW", least = 0, most = 60000, step = 1, grows = "weight" },
	{ key = "planing", label = "Planing speed", unit = "m/s", least = 0, most = 30, step = 0.5, grows = "root" },
	{ key = "rudder", label = "Rudder area", unit = "m²", least = 0, most = 60, step = 0.01, grows = "area" },
	{ key = "holds", label = "Watertight holds", unit = "", least = 1, most = 6, step = 1 },
	{ key = "walls", label = "Height of the walls between holds", unit = "%", least = 0, most = 100, step = 5 },
	{ key = "pump", label = "Bilge pump", unit = "kg/s", least = 0, most = 5000, step = 0.1, grows = "weight" },
	{ key = "cabin_at", label = "Cabin, forward or aft", unit = "%", least = -34, most = 38, step = 1 },
}
Hulls.FIELDS = FIELDS

local CHOICES = {
	shape = { names = Hulls.SHAPE_NAMES, of = SHAPES },
	top = { names = Hulls.TOP_NAMES, of = TOPS },
	motor = { names = Hulls.MOTOR_NAMES, of = MOTORS },
	rig = { names = { "none", "cat", "sloop", "gaff", "lateen", "lug", "square" } },
}
Hulls.CHOICES = CHOICES
local COLOURS = { "paint", "stripe", "deck", "cloth" }

local function kind(label: string, about: string, d: any)
	d.label, d.about = label, about
	return d
end

-- The catalogue: ordinary boats with their real sizes, weights and power.
local KINDS = {
	raft = kind("Raft", "Logs lashed together. Carries anything, goes nowhere fast.", { shape = "raft", length = 4, beam = 3, depth = 0.36, weight = 2000, keel = 0, ballast = 0, crew = 0, rig = "lug", sail = 8, mast = 3.4, masts = 1, motor = "oars", power = 0.25, planing = 0, rudder = 0.25, holds = 1, walls = 0, pump = 0, top = "open", paint = "#7a5a3a", stripe = "#5a3f27", deck = "#8d6b45", cloth = "#d8c9a4" }),
	rowboat = kind("Rowing boat", "A light open boat with a pair of oars.", { shape = "round", length = 3.8, beam = 1.5, depth = 0.62, weight = 210, keel = 0.06, ballast = 0, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "oars", power = 0.22, planing = 0, rudder = 0.08, holds = 1, walls = 0, pump = 0, top = "open", paint = "#3f7d8c", stripe = "#f4efe2", deck = "#b98a55", cloth = "#f4efe2" }),
	dinghy = kind("Sailing dinghy", "Quick, light and easy to tip. The boat most people learn in.", { shape = "round", length = 4.2, beam = 1.6, depth = 0.6, weight = 230, keel = 0.8, ballast = 0, crew = 85, rig = "cat", sail = 8.5, mast = 5.6, masts = 1, motor = "none", power = 0, planing = 0, rudder = 0.14, holds = 1, walls = 0, pump = 0, top = "open", paint = "#f2f0ea", stripe = "#d9412f", deck = "#e4ddcd", cloth = "#f7f5ef" }),
	skiff = kind("Outboard skiff", "A flat working boat with a motor on the back.", { shape = "flat", length = 5, beam = 1.9, depth = 0.75, weight = 430, keel = 0, ballast = 0, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "outboard", power = 22, planing = 5, rudder = 0, holds = 1, walls = 0, pump = 0.4, top = "open", paint = "#5f7f6c", stripe = "#e9e4d4", deck = "#a9a28f", cloth = "#f7f5ef" }),
	speedboat = kind("Speedboat", "Leaps onto the water and stays there.", { shape = "vee", length = 7.2, beam = 2.4, depth = 1.15, weight = 1650, keel = 0, ballast = 0, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "jet", power = 210, planing = 7.5, rudder = 0, holds = 2, walls = 60, pump = 1.5, top = "cuddy", paint = "#f4f4f2", stripe = "#1f4e9c", deck = "#c99a62", cloth = "#f7f5ef" }),
	sloop = kind("Sloop", "A cruising yacht that heels, digs in and goes.", { shape = "round", length = 9.4, beam = 3.1, depth = 1.7, weight = 4400, keel = 1, ballast = 40, crew = 0, rig = "sloop", sail = 50, mast = 12.4, masts = 1, motor = "inboard", power = 14, planing = 0, rudder = 0.75, holds = 3, walls = 60, pump = 1.2, top = "cabin", paint = "#1f3a5f", stripe = "#f4efe2", deck = "#c79a63", cloth = "#f7f5ef" }),
	cutter = kind("Gaff cutter", "An old smuggler's hull with a big four-cornered sail.", { shape = "round", length = 13, beam = 4, depth = 2.5, weight = 17500, keel = 0.5, ballast = 32, crew = 0, rig = "gaff", sail = 120, mast = 13, masts = 1, motor = "none", power = 0, planing = 0, rudder = 1.5, holds = 3, walls = 50, pump = 2, top = "cuddy", paint = "#23262b", stripe = "#c8a24a", deck = "#b88a55", cloth = "#a8573a" }),
	catamaran = kind("Catamaran", "Two slim hulls, hardly any lean, quick on a reach.", { shape = "twin", length = 11.5, beam = 6.2, depth = 1.9, weight = 6200, keel = 0.4, ballast = 0, crew = 0, rig = "sloop", sail = 82, mast = 15, masts = 1, motor = "outboard", power = 30, planing = 0, rudder = 0.8, holds = 4, walls = 90, pump = 2, top = "cabin", paint = "#f4f4f2", stripe = "#2a8f8a", deck = "#dcd6c8", cloth = "#f7f5ef" }),
	outrigger = kind("Outrigger canoe", "A slim hull and two floats, built for warm water and long reaches.", { shape = "tri", length = 8, beam = 4.4, depth = 0.95, weight = 620, keel = 0.3, ballast = 0, crew = 150, rig = "lateen", sail = 17, mast = 5.4, masts = 1, motor = "oars", power = 0.4, planing = 0, rudder = 0.25, holds = 1, walls = 0, pump = 0, top = "open", paint = "#8b3d25", stripe = "#e3c27a", deck = "#b07d49", cloth = "#e7d3a1" }),
	longship = kind("Longship", "Long, light and shallow, under one wide sail or thirty oars.", { shape = "round", length = 19, beam = 4, depth = 1.7, weight = 11500, keel = 0.3, ballast = 12, crew = 600, rig = "square", sail = 85, mast = 11, masts = 1, motor = "oars", power = 6, planing = 0, rudder = 1.2, holds = 1, walls = 0, pump = 0.8, top = "open", paint = "#5c3b22", stripe = "#c23b22", deck = "#96683c", cloth = "#c9b48a" }),
	brig = kind("Brig", "Two masts of square sails and a crew to work them.", { shape = "round", length = 29, beam = 8, depth = 5, weight = 285000, keel = 0.5, ballast = 28, crew = 0, rig = "square", sail = 780, mast = 27, masts = 2, motor = "none", power = 0, planing = 0, rudder = 6, holds = 4, walls = 40, pump = 14, top = "castle", paint = "#2a2320", stripe = "#d8b25a", deck = "#a87d4c", cloth = "#ece3cb" }),
	trawler = kind("Trawler", "Heavy, slow and happy in bad weather.", { shape = "round", length = 17, beam = 5.6, depth = 3.3, weight = 92000, keel = 0.3, ballast = 24, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "inboard", power = 260, planing = 0, rudder = 2.2, holds = 4, walls = 85, pump = 12, cabin_at = -8, top = "wheelhouse", paint = "#b5342a", stripe = "#f4efe2", deck = "#7d8a86", cloth = "#f7f5ef" }),
	tug = kind("Tug", "All engine. Pulls ships ten times its size.", { shape = "round", length = 23, beam = 8.4, depth = 4.4, weight = 300000, keel = 0.3, ballast = 26, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "inboard", power = 2600, planing = 0, rudder = 5, holds = 4, walls = 90, pump = 40, cabin_at = -7, top = "wheelhouse", paint = "#1d2a33", stripe = "#e08a1e", deck = "#5f3b2c", cloth = "#f7f5ef" }),
	lifeboat = kind("Lifeboat", "Goes out when others come in, and rolls back upright by itself.", { shape = "vee", length = 14, beam = 4.6, depth = 2.4, weight = 21000, keel = 0.3, ballast = 42, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "jet", power = 650, planing = 10, rudder = 0, holds = 6, walls = 100, pump = 25, top = "sealed", paint = "#e8622a", stripe = "#1f3a5f", deck = "#d8d5cc", cloth = "#f7f5ef" }),
	patrol = kind("Patrol boat", "Fast, steady and divided into many holds.", { shape = "vee", length = 21, beam = 5.6, depth = 3, weight = 46000, keel = 0, ballast = 18, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "inboard", power = 2400, planing = 10, rudder = 1, holds = 5, walls = 100, pump = 30, top = "bridge", paint = "#8d99a3", stripe = "#39434b", deck = "#6d7780", cloth = "#f7f5ef" }),
	barge = kind("Barge", "A long flat box for cargo.", { shape = "flat", length = 30, beam = 8, depth = 2.8, weight = 260000, keel = 0, ballast = 0, crew = 0, rig = "none", sail = 0, mast = 0, masts = 1, motor = "inboard", power = 300, planing = 0, rudder = 4, holds = 5, walls = 80, pump = 15, cabin_at = 33, top = "wheelhouse", paint = "#37424a", stripe = "#a33b2a", deck = "#7b5e45", cloth = "#f7f5ef" }),
}
Hulls.KINDS = KINDS
Hulls.KIND_NAMES = { "raft", "rowboat", "dinghy", "skiff", "speedboat", "sloop", "cutter", "catamaran", "outrigger", "longship", "brig", "trawler", "tug", "lifeboat", "patrol", "barge" }

local ALSO = {
	yacht = "sloop", sailboat = "sloop", sailing_boat = "sloop", rowing_boat = "rowboat", canoe = "outrigger", trimaran = "outrigger", cat = "catamaran",
	motorboat = "skiff", fishing_boat = "trawler", ship = "brig", pirate_ship = "brig", viking = "longship", viking_ship = "longship", powerboat = "speedboat", scow = "barge",
}

local function field_of(key: string): any
	for _, field in FIELDS do
		if field.key == key then
			return field
		end
	end
	return nil
end
Hulls.field = field_of

-- A design with every number inside its range, those not said following the
-- boat's size. `said` is what the person or the words gave.
function Hulls.make(kind_name: string, said: { [string]: any }): Design
	local base = KINDS[kind_name] or KINDS.sloop
	local name = if KINDS[kind_name] then kind_name else "sloop"
	local d: any = { kind = name }
	for key in CHOICES do
		d[key] = said[key] or base[key]
	end
	for _, key in COLOURS do
		d[key] = said[key] or base[key]
	end
	local function number(key: string, grown: number): number
		local field = field_of(key)
		return clamp(said[key] or grown, field.least, field.most)
	end
	d.length = number("length", base.length)
	local k = d.length / base.length
	local grown = { length = k, area = k * k, root = math.sqrt(k) }
	for _, field in FIELDS do
		if field.key ~= "length" then
			if field.grows == "bulk" then
				d[field.key] = number(field.key, base[field.key] * (d.length * d.beam * d.depth) / (base.length * base.beam * base.depth))
				grown.weight = d.weight / base.weight
			elseif field.key == "cabin_at" then
				local at = if d.top == base.top then base.cabin_at else nil
				d.cabin_at = number("cabin_at", at or (TOPS[d.top].at or 0) * 100)
			else
				d[field.key] = number(field.key, base[field.key] * (if field.grows then grown[field.grows] else 1))
			end
		end
	end
	d.masts, d.holds = math.floor(d.masts + 0.5), math.floor(d.holds + 0.5)
	-- A rig or motor added to a kind that has none gets a sensible size.
	if d.rig ~= "none" and d.sail <= 0 and said.sail == nil then
		d.sail = math.floor(d.length * d.beam * 1.5 + 0.5)
	end
	if d.rig ~= "none" and d.mast <= 0 then
		d.mast = d.length * 1.15
	end
	if d.motor ~= "none" and d.power <= 0 and said.power == nil then
		d.power = math.max(d.weight / 1000 * (if d.motor == "oars" then 0.4 else 5), 0.2)
	end
	if d.motor == "none" then
		d.power = 0
	end
	if d.rig == "none" then
		d.sail = 0
	end
	-- A hull changed to one that rises onto the water does so at the speed
	-- its length asks for.
	if d.shape ~= base.shape and SHAPES[d.shape].planes and d.planing <= 0 and said.planing == nil then
		d.planing = 2.6 * math.sqrt(d.length)
	end
	-- A steering blade, unless the motor itself swings.
	if d.rudder <= 0 and d.motor ~= "outboard" and d.motor ~= "jet" then
		d.rudder = clamp(d.length * d.depth * 0.04, 0.05, 60)
	end
	return d
end

-- A number in the fewest figures a boat needs, always as plain digits.
local function tidy(n: number): string
	local size = math.abs(n)
	if size >= 1000 then
		return string.format("%.0f", n)
	end
	return string.format("%g", if size >= 10 then math.floor(n * 10 + 0.5) / 10 else math.floor(n * 1000 + 0.5) / 1000)
end
Hulls.tidy = tidy

-- Reads a design's words; answers nil and what is wrong, in plain words.
function Hulls.read(text: string): (Design?, string?)
	local kind_name = nil
	local said: { [string]: any } = {}
	for part in string.gmatch(text .. ",", "%s*([^,\n;]*)[,\n;]") do
		local line = string.match(part, "^(.-)%s*$") :: string
		if line == "" then
			continue
		end
		local word, rest = string.match(line, "^([%a_]+)%s*[:=]?%s*(.*)$")
		if not word then
			return nil, `"{line}" isn't something a boat has. Write a name and a value, such as length 12.`
		end
		local key = string.lower(word)
		if rest == "" or (kind_name == nil and next(said) == nil and tonumber(rest) == nil and not CHOICES[key] and not table.find(COLOURS, key)) then
			local whole = string.gsub(string.lower(line), "[%s%-]+", "_")
			local found = if KINDS[whole] then whole else ALSO[whole]
			if not found then
				return nil, `"{line}" isn't a kind of boat here. Write a kind and then what to change, such as sloop, length 9, paint #f4f1e8. The kinds are {table.concat(Hulls.KIND_NAMES, ", ")}.`
			elseif kind_name then
				return nil, "A design starts from one kind of boat."
			end
			kind_name = found
			continue
		end
		if CHOICES[key] then
			local value = string.lower(rest)
			if not table.find(CHOICES[key].names, value) then
				return nil, `{key} is one of {table.concat(CHOICES[key].names, ", ")}.`
			end
			said[key] = value
		elseif table.find(COLOURS, key) then
			if not string.match(rest, "^#%x%x%x%x%x%x$") then
				return nil, `{key} is a colour such as #803020.`
			end
			said[key] = string.lower(rest)
		else
			local field = field_of(key)
			local value = tonumber((string.match(rest, "^%-?[%d%.]+[eE][%+%-]?%d+") or string.match(rest, "^%-?[%d%.]+") or ""))
			if not field then
				return nil, `"{word}" isn't something a boat has here. Try length, beam, depth, weight, keel, ballast, sail, mast, power, rudder, holds or pump.`
			elseif not value then
				return nil, `{key} needs a number, such as {key} {tidy(KINDS.sloop[key] or 0)}.`
			elseif value < field.least or value > field.most then
				return nil, `{key} goes from {tidy(field.least)} to {tidy(field.most)}.`
			end
			said[key] = value
		end
	end
	return Hulls.make(kind_name or "sloop", said), nil
end

-- A short mark for a design's words, for keeping things by: the same words
-- always make the same mark.
function Hulls.mark(design: string): string
	local a, b = 5381, 52711
	for i = 1, #design do
		local c = string.byte(design, i)
		a = (a * 33 + c) % 4294967296
		b = (b * 31 + c * 7) % 4294967296
	end
	return string.format("%08x%08x", a, b)
end

-- The designs in a list of them split by semicolons.
function Hulls.list(designs: string): { string }
	local out = {}
	for one in string.gmatch(designs, "[^;]+") do
		local design = string.match(one, "^%s*(.-)%s*$") :: string
		if design ~= "" then
			table.insert(out, design)
		end
	end
	return out
end

-- A design in as few words as say it: its kind, then what differs from
-- what the kind would have at its size.
function Hulls.write(d: Design): string
	local parts = { d.kind }
	local said: { [string]: any } = {}
	local any_d: any = d
	local function differs(key: string): boolean
		local plain: any = Hulls.make(d.kind, said)
		if type(any_d[key]) == "number" then
			return math.abs(plain[key] - any_d[key]) > math.max(math.abs(any_d[key]) * 0.0005, 0.0005)
		end
		return plain[key] ~= any_d[key]
	end
	local function say(key: string)
		if differs(key) then
			local value = any_d[key]
			local words = if type(value) == "number" then tidy(value) else value
			said[key] = if type(value) == "number" then tonumber(words) else value
			table.insert(parts, `{key} {words}`)
		end
	end
	for _, key in { "shape", "length", "beam", "depth", "weight", "rig", "motor", "top" } do
		say(key)
	end
	for _, field in FIELDS do
		if not said[field.key] then
			say(field.key)
		end
	end
	for _, key in COLOURS do
		say(key)
	end
	return table.concat(parts, ", ")
end

-- The solid boxes ---------------------------------------------------------

export type Box = { name: string, x: number, y: number, z: number, w: number, h: number, d: number, hull: boolean }

-- The boxes a boat floats and collides by, the first its own body and the
-- rest fixed to it: `x`, `y`, `z` each one's middle and `w`, `h`, `d` its
-- size. The one above the deck is its cabin, which holds it up when it is
-- on its side.
function Hulls.boxes(d: Design): { Box }
	local s = SHAPES[d.shape]
	local boxes: { Box } = {}
	local top = d.depth / 2
	local function box(name: string, x: number, z: number, w: number, h: number, long: number, y_top: number, hull: boolean)
		table.insert(boxes, { name = name, x = x, y = y_top - h / 2, z = z, w = w, h = h, d = long, hull = hull })
	end
	if d.shape == "twin" then
		local each = clamp(d.length / 10, d.beam * 0.1, d.beam * 0.3)
		local side = d.beam / 2 - each / 2
		box("deck", 0, d.length * 0.04, d.beam - each * 2, d.depth * 0.16, d.length * 0.6, top, true)
		box("port", -side, 0, each * 0.86, d.depth * s.low, d.length * s.long, top, true)
		box("starboard", side, 0, each * 0.86, d.depth * s.low, d.length * s.long, top, true)
	elseif d.shape == "tri" then
		local main = clamp(d.length / 9, d.beam * 0.12, d.beam * 0.4)
		local float = main * 0.42
		local side = d.beam / 2 - float / 2
		box("hull", 0, 0, main * 0.84, d.depth * s.low, d.length * s.long, top, true)
		box("port", -side, 0, float, d.depth * 0.5, d.length * 0.62, top - d.depth * 0.36, true)
		box("starboard", side, 0, float, d.depth * 0.5, d.length * 0.62, top - d.depth * 0.36, true)
	elseif s.rail then
		-- The sides flare out to a deck wider than the hull under it: people
		-- can stand right to its edge, and a lean that puts it under meets
		-- its lift.
		local slab = d.depth * 0.14
		box("hull", 0, 0, d.beam * s.wide, d.depth * s.low - slab, d.length * s.long, top - slab, true)
		box("deck", 0, 0, d.beam * s.rail, slab, d.length * 0.92, top, true)
	else
		box("hull", 0, 0, d.beam * s.wide, d.depth * s.low, d.length * s.long, top, true)
	end
	local cabin = TOPS[d.top]
	if cabin.long then
		local high = Hulls.top_height(d)
		box("top", 0, d.length * d.cabin_at / 100, d.beam * cabin.wide, high, d.length * cabin.long, top + high, false)
	end
	return boxes
end

-- How tall what stands on the deck is: a cabin has to fit people, so it
-- grows slowly with the boat.
function Hulls.top_height(d: Design): number
	local cabin = TOPS[d.top]
	if not cabin.high then
		return 0
	end
	return cabin.high * clamp((d.length / 10) ^ 0.45, 0.6, 2.4)
end

-- The volume of the hull itself, cubic metres: what its holds can fill
-- with.
function Hulls.volume(d: Design): number
	local v = 0
	for _, box in Hulls.boxes(d) do
		if box.hull then
			v += box.w * box.h * box.d
		end
	end
	return v
end

-- How high a boat balances over the middle of its hull: the hull and what
-- is in it a little under the middle, its cabin and rig above, the weight
-- in its keel at the bottom.
function Hulls.balance(d: Design): number
	local low = -d.depth / 2 - d.keel * 0.35
	local keel = d.ballast / 100
	local body = if d.shape == "raft" then 0 else -d.depth * 0.04
	local lift = 0
	if d.top ~= "open" then
		lift += Hulls.top_height(d) * 0.05
	end
	if d.rig ~= "none" then
		lift += d.mast * 0.012
	end
	return (body + lift) * (1 - keel) + low * keel
end

-- Floating ----------------------------------------------------------------

-- How much of a float `reach` metres tall each way is wet with the surface
-- `over` metres above its middle, 0 to 1, and how far below its middle the
-- water it pushes aside balances: a ball cut by the water.
function Hulls.wet(reach: number, over: number): (number, number)
	local deep = clamp(over + reach, 0, 2 * reach)
	if deep <= 0 then
		return 0, 0
	elseif deep >= 2 * reach then
		return 1, 0
	end
	local share = deep * deep * (3 * reach - deep) / (4 * reach * reach * reach)
	local rest = 2 * reach - deep
	return share, 3 * rest * rest / (4 * (3 * reach - deep))
end

export type Afloat = {
	mass: number,
	centre: number, -- how high it balances over the middle of its hull
	floats: { { x: number, y: number, volume: number, hx: number, hy: number, area: number } },
	volume: number,
	-- At rest: where the surface stands over its balance point, nil when it
	-- goes under, how high the middle of its wet part is over its keel line,
	-- and the square metres of its hull's plan the water has hold of.
	rides: number?,
	low: number,
	skin: number,
}

-- A boat's floats: eight to a box, one in each corner. The pair fore and
-- aft of each other are the same in a lean, so they are kept as one.
function Hulls.floats(d: Design, extra: number?): Afloat
	local floats = {}
	local volume = 0
	for _, box in Hulls.boxes(d) do
		local hx, hy, hz = box.w / 2, box.h / 2, box.d / 2
		for _, sx in { -0.5, 0.5 } do
			for _, sy in { -0.5, 0.5 } do
				local v = 2 * hx * hy * hz
				table.insert(floats, { x = box.x + sx * hx, y = box.y + sy * hy, volume = v, hx = hx, hy = hy, area = 2 * hx * hz })
				volume += v
			end
		end
	end
	local a = { mass = d.weight + (extra or 0), centre = Hulls.balance(d), floats = floats, volume = volume, rides = nil, low = 0, skin = 0 }
	local at, _, low, skin = Hulls.lean(a, 0)
	a.rides, a.low, a.skin = at, low, skin
	return a
end

-- Where the surface stands over the balance point with the boat leaning
-- `heel` degrees (starboard down), its righting arm in metres (positive
-- when it comes back up), how high the middle of its wet part is over its
-- keel line, and how much of its plan is wet; nil when it is too heavy to
-- float.
function Hulls.lean(a: Afloat, heel: number): (number?, number, number, number)
	local s, c = math.sin(math.rad(heel)), math.cos(math.rad(heel))
	local wanted = a.mass / WATER
	if wanted >= a.volume then
		local all = 0
		for _, f in a.floats do
			all += f.area
		end
		return nil, 0, 0, all
	end
	local xs, ys, reaches = {}, {}, {}
	local low, high = math.huge, -math.huge
	for i, f in a.floats do
		local up = f.y - a.centre
		xs[i] = f.x * c + up * s
		ys[i] = up * c - f.x * s
		reaches[i] = math.max((math.abs(s) * f.hx + math.abs(c) * f.hy) / 2, 1e-3)
		low = math.min(low, ys[i] - reaches[i])
		high = math.max(high, ys[i] + reaches[i])
	end
	-- The surface that holds her up: each guess is mended by how fast the
	-- water she pushes aside grows there, or halves what is left when that
	-- throws it past an end.
	local at = (low + high) / 2
	for _ = 1, 40 do
		local held, grows = 0, 0
		for i, f in a.floats do
			local reach = reaches[i]
			local wet = math.max(math.min(at - ys[i] + reach, 2 * reach), 0)
			local each = f.volume / (4 * reach * reach * reach)
			held += each * wet * wet * (3 * reach - wet)
			grows += each * 3 * wet * (2 * reach - wet)
		end
		if held < wanted then
			low = at
		else
			high = at
		end
		local new = at + (wanted - held) / grows
		if not (new >= low and new <= high) then
			new = (low + high) / 2
		end
		local step = math.abs(new - at)
		at = new
		if step < 1e-9 then
			break
		end
	end
	local arm, deep, total, skin = 0, 0, 0, 0
	for i, f in a.floats do
		local share, below = Hulls.wet(reaches[i], at - ys[i])
		local v = f.volume * share
		skin += f.area * share
		arm += v * xs[i]
		deep += v * (ys[i] - below)
		total += v
	end
	return at, arm / total, deep / total, skin
end

-- How many times its drag a hull meets with the waves it makes.
function Hulls.waves(speed: number, length: number, planing: number): number
	local froude = speed / math.sqrt(GRAVITY * math.max(length, 0.1))
	local f4 = froude ^ 4
	local pushing = 1
	if planing > 0 then
		pushing = math.max(0, 1 - (speed / planing) ^ 2)
	end
	return 1 + 6 * pushing * f4 / (f4 + 0.45 ^ 4)
end

-- The settings a boat's water parts take in the game, from its design.
function Hulls.settings(d: Design): { drag: number, keel: number, planing: number }
	local s = SHAPES[d.shape]
	return {
		drag = s.drag,
		keel = clamp(s.grip + 1.6 * d.keel / math.max(d.depth, 0.1), 0.1, 6),
		planing = if s.planes and d.motor ~= "none" then d.planing else 0,
	}
end

-- The hull's drag at a speed, newtons, riding as deep as it does there,
-- and how much of it is wet.
function Hulls.drag(d: Design, a: Afloat, speed: number): (number, number)
	local set = Hulls.settings(d)
	local rest = clamp(a.mass / (WATER * a.volume), 0.01, 1)
	local wet = rest
	if set.planing > 0 and speed > 0 then
		local share = math.min((speed / set.planing) ^ 2, 2)
		for _ = 1, 8 do
			local lift = math.min(0.5 * share * (wet / rest), 1.5)
			wet = (wet + rest * math.max(1 - lift, 0.02)) / 2
		end
	end
	local linear = 0.15 * math.min(5 / d.length, 1) * a.mass * wet * speed
	local squared = 0.5 * WATER * set.drag * Hulls.waves(speed, d.length, set.planing) * a.skin * wet / rest * speed * speed
	return linear + squared, wet
end

-- How hard a motor pushes going at a speed, newtons.
function Hulls.push(d: Design, speed: number): number
	local watts = d.power * 1000
	local thrust = Hulls.thrust(d)
	return math.min(0.6 * watts / math.max(speed, 0.5), thrust)
end

-- Its push at rest: oars and jets push less for their power than a
-- propeller does.
function Hulls.thrust(d: Design): number
	return d.power * 1000 * (if d.motor == "oars" then 0.45 elseif d.motor == "jet" then 0.075 elseif d.motor == "outboard" then 0.09 else 0.14)
end

function Hulls.top_speed(d: Design, a: Afloat): number
	if d.power <= 0 then
		return 0
	end
	-- Climb to it as the boat does, so a hull that can't get over its own
	-- bow wave stays behind it.
	local speed = 0
	local step = 0.05
	while speed < 60 do
		if Hulls.push(d, speed + step) < (Hulls.drag(d, a, speed + step)) then
			break
		end
		speed += step
	end
	return speed
end

-- Where the sails pull and the hull grips, for the boat's lean.
function Hulls.sail_height(d: Design, high: number): number
	return d.depth / 2 + d.mast * high
end

export type Curve = { { heel: number, arm: number } }

export type Figures = {
	floats: boolean,
	draft: number, -- how deep the hull sits, without its keel
	needs: number, -- the depth of water it needs, keel and all
	side: number, -- how much side shows over the water
	spare: number, -- kilograms more it can carry before it goes under
	middle: number, -- the waterline over the middle of the hull
	stiff: number, -- metacentric height, metres
	curve: Curve,
	most_arm: number,
	most_at: number,
	vanishes: number, -- the lean it won't come back from, degrees
	dips: number, -- the lean that puts its deck edge under, degrees
	rolls: number, -- seconds to roll there and back
	hull_speed: number,
	top_speed: number,
	holds: number, -- kilograms each hold takes
	centre: number,
	grip: number, -- how high the hull grips the water, over its middle
	volume: number,
}

-- Everything the Dockyard shows about a design.
function Hulls.figures(d: Design, extra: number?): Figures
	local a = Hulls.floats(d, extra)
	local curve: Curve = {}
	local at, wet_middle = a.rides, a.low
	local volume = Hulls.volume(d)
	if not at then
		return {
			floats = false, draft = d.depth, needs = d.depth + d.keel, side = 0, spare = a.volume * WATER - a.mass, middle = d.depth / 2, stiff = 0, curve = curve,
			most_arm = 0, most_at = 0, vanishes = 0, dips = 0, rolls = 0, hull_speed = 1.25 * math.sqrt(d.length), top_speed = 0,
			holds = volume * WATER / d.holds, centre = a.centre, grip = 0, volume = volume,
		}
	end
	local middle = at + a.centre
	local most, most_at, vanishes, dips = 0, 0, 180, 90
	local dipped = false
	for heel = 0, 180, 5 do
		local surface, arm = Hulls.lean(a, heel)
		if heel == 0 then
			arm = 0
		end
		table.insert(curve, { heel = heel, arm = arm })
		if arm > most then
			most, most_at = arm, heel
		end
		if heel > 0 and heel < 180 and arm < 0 and vanishes == 180 then
			local before = curve[#curve - 1]
			vanishes = before.heel + 5 * before.arm / math.max(before.arm - arm, 1e-6)
		end
		if not dipped and surface then
			local s, c = math.sin(math.rad(heel)), math.cos(math.rad(heel))
			local edge = (d.depth / 2 - a.centre) * c - d.beam / 2 * s
			if edge < surface then
				dipped, dips = true, heel
			end
		end
	end
	local _, small = Hulls.lean(a, 2)
	local stiff = small / math.sin(math.rad(2))
	local wide = d.beam * SHAPES[d.shape].wide
	local round = a.mass * (wide * wide + d.depth * d.depth) / 12
	return {
		floats = true,
		draft = middle + d.depth / 2,
		needs = middle + d.depth / 2 + d.keel,
		side = d.depth / 2 - middle,
		spare = volume * WATER - a.mass,
		middle = middle,
		stiff = stiff,
		curve = curve,
		most_arm = most,
		most_at = most_at,
		vanishes = vanishes,
		dips = dips,
		rolls = if stiff > 0 then 2 * math.pi * math.sqrt(round / (a.mass * GRAVITY * stiff)) else 0,
		hull_speed = 1.25 * math.sqrt(d.length),
		top_speed = Hulls.top_speed(d, a),
		holds = volume * WATER / d.holds,
		centre = a.centre,
		grip = a.centre + wet_middle,
		volume = volume,
	}
end

-- The righting moment at a lean, newton metres, read off the curve.
function Hulls.rights(f: Figures, mass: number, heel: number): number
	local h = clamp(math.abs(heel), 0, 180)
	local i = math.min(math.floor(h / 5) + 1, #f.curve - 1)
	if i < 1 then
		return 0
	end
	local a, b = f.curve[i], f.curve[i + 1]
	return mass * GRAVITY * (a.arm + (b.arm - a.arm) * (h - a.heel) / 5)
end

-- The most the crew's weight can hold down the windward side, newton
-- metres: they sit out over the rail as the boat leans.
function Hulls.crew_moment(d: Design): number
	return d.crew * GRAVITY * d.beam * 0.6
end

-- The boat as the sail rules want it (see sails.luau): `high` is how high
-- up the mast its rig pulls.
function Hulls.sailer(d: Design, f: Figures, high: number, lean: number?): any
	local a = Hulls.floats(d)
	local set = Hulls.settings(d)
	local wet = clamp(a.mass / (WATER * a.volume), 0.01, 1)
	local lean_to = lean or clamp(math.min(f.dips * 0.75, f.most_at * 0.7), 6, 26)
	return {
		rig = d.rig,
		area = d.sail,
		drag = function(speed: number): number
			return (Hulls.drag(d, a, speed))
		end,
		slide = function(force: number, _speed: number): number
			local square = 0.5 * WATER * set.keel * a.skin
			local line = 1.5 * a.mass * wet
			return (-line + math.sqrt(line * line + 4 * square * force)) / (2 * square)
		end,
		rights = function(heel: number): number
			return Hulls.rights(f, a.mass, heel) + Hulls.crew_moment(d) * clamp(math.abs(heel) / 6, 0, 1)
		end,
		lever = Hulls.sail_height(d, high) - f.grip,
		lean = lean_to,
	}
end

-- What a boat needs to know of itself while it sails, worked out once: a
-- few numbers from its design, cheap to make where the whole of
-- `figures` isn't. `high` is how high up the mast its rig pulls.
export type Facts = {
	mass: number,
	length: number,
	beam: number,
	depth: number,
	volume: number,
	spare: number, -- kilograms more it carries before it goes under
	middle: number, -- the waterline over the middle of the hull
	lever: number, -- how far over its grip on the water the sails pull
	lean: number, -- the most it is sailed heeled, degrees
	stands: number, -- the heeling moment it stands up to at that lean
	crew: number,
	planing: number, -- the speed it rides on top of the water from, or 0
}

function Hulls.facts(d: Design, high: number): Facts
	local a = Hulls.floats(d)
	local volume = Hulls.volume(d)
	local at, wet_middle = a.rides, a.low
	local middle = if at then at + a.centre else d.depth / 2
	-- Heeled until the deck is nearly wet, or as far as it stands well.
	local dips = math.deg(math.atan2(math.max(d.depth / 2 - middle, 0), d.beam / 2))
	local lean = clamp(dips * 0.75, 6, 26)
	local crew = Hulls.crew_moment(d)
	local stands = 0
	if at then
		for _ = 1, 4 do
			local _, arm = Hulls.lean(a, lean)
			stands = a.mass * GRAVITY * math.max(arm, 0) + crew
			if arm > 0 then
				break
			end
			lean *= 0.6
		end
	end
	return {
		mass = a.mass,
		length = d.length,
		beam = d.beam,
		depth = d.depth,
		volume = volume,
		spare = volume * WATER - a.mass,
		middle = middle,
		lever = Hulls.sail_height(d, high) - (a.centre + wet_middle),
		lean = lean,
		stands = stands,
		crew = crew,
		planing = Hulls.settings(d).planing,
	}
end

return Hulls
