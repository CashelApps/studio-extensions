-- The sea and the wind, for any game with boats: how hard it blows, how
-- high the waves stand for it, gusts, the wind a moving boat feels, and
-- weather plans written in plain words.
--
-- Everything here is plain rules and numbers in metres, seconds and
-- kilograms. It never touches a game, so the Studio's Dockyard, the
-- game's behaviours and any other engine can use the same file.
--
-- Directions are compass degrees: 0 is north (-z), 90 is east (+x). A wind
-- is named by where it blows FROM, as sailors name it.

local Sea = {}

-- The Beaufort scale: each force's words, the sea a wind of that force
-- raises on open water (the Douglas scale engines and charts use, 0 to 9),
-- its waves' height in metres, and the sky it comes with (cloud and rain
-- from 0 to 1, and how far you can see, as a share of a clear day).
local FORCES = {
	[0] = { word = "calm", sea = 0, waves = 0, cloud = 0.1, rain = 0, clear = 1 },
	{ word = "light air", sea = 1, waves = 0.1, cloud = 0.15, rain = 0, clear = 1 },
	{ word = "light breeze", sea = 1.6, waves = 0.2, cloud = 0.2, rain = 0, clear = 1 },
	{ word = "gentle breeze", sea = 2.4, waves = 0.6, cloud = 0.25, rain = 0, clear = 1 },
	{ word = "moderate breeze", sea = 3.2, waves = 1, cloud = 0.35, rain = 0, clear = 0.95 },
	{ word = "fresh breeze", sea = 4, waves = 2, cloud = 0.5, rain = 0, clear = 0.9 },
	{ word = "strong breeze", sea = 5, waves = 3, cloud = 0.7, rain = 0.15, clear = 0.75 },
	{ word = "near gale", sea = 5.6, waves = 4, cloud = 0.85, rain = 0.35, clear = 0.6 },
	{ word = "gale", sea = 6.2, waves = 5.5, cloud = 0.95, rain = 0.55, clear = 0.45 },
	{ word = "strong gale", sea = 7, waves = 7, cloud = 1, rain = 0.7, clear = 0.35 },
	{ word = "storm", sea = 7.8, waves = 9, cloud = 1, rain = 0.85, clear = 0.25 },
	{ word = "violent storm", sea = 8.4, waves = 11.5, cloud = 1, rain = 1, clear = 0.18 },
	{ word = "hurricane", sea = 9, waves = 14, cloud = 1, rain = 1, clear = 0.12 },
}
Sea.FORCES = FORCES

-- Words a plan or a setting may use for a force, besides the scale's own.
local WORDS = {
	still = 0, glassy = 0, calm = 0, light = 2, gentle = 3, breeze = 4, moderate = 4, breezy = 4,
	fresh = 5, strong = 6, windy = 6, near_gale = 7, gale = 8, severe = 9, strong_gale = 9,
	storm = 10, stormy = 10, violent = 11, violent_storm = 11, hurricane = 12, typhoon = 12,
	light_air = 1, light_breeze = 2, gentle_breeze = 3, moderate_breeze = 4, fresh_breeze = 5, strong_breeze = 6,
}

local COMPASS = {
	"north", "north-north-east", "north-east", "east-north-east", "east", "east-south-east", "south-east", "south-south-east",
	"south", "south-south-west", "south-west", "west-south-west", "west", "west-north-west", "north-west", "north-north-west",
}
local SHORT = { "n", "nne", "ne", "ene", "e", "ese", "se", "sse", "s", "ssw", "sw", "wsw", "w", "wnw", "nw", "nnw" }

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- An angle brought to -180 up to 180.
function Sea.turn(degrees: number): number
	local d = (degrees + 180) % 360 - 180
	return if d == -180 then 180 else d
end

-- An angle brought to 0 up to 360.
function Sea.around(degrees: number): number
	return degrees % 360
end

-- The wind's speed in metres a second at a force, and back.
function Sea.wind_of(force: number): number
	return 0.836 * clamp(force, 0, 12) ^ 1.5
end

function Sea.force_of(wind: number): number
	return clamp((math.max(wind, 0) / 0.836) ^ (2 / 3), 0, 12)
end

function Sea.knots(metres_a_second: number): number
	return metres_a_second * 1.943844
end

-- One of a force's numbers (`sea`, `waves`, `cloud`, `rain`, `clear`),
-- eased between the two whole forces it lies between.
function Sea.at_force(force: number, what: string): number
	local f = clamp(force, 0, 12)
	local low = math.floor(f)
	local high = math.min(low + 1, 12)
	return mix((FORCES[low] :: any)[what], (FORCES[high] :: any)[what], f - low)
end

-- The scale's words for a force: "gale", "light breeze".
function Sea.word(force: number): string
	return FORCES[math.floor(clamp(force, 0, 12) + 0.5)].word
end

-- A number a person could have meant: not one without an end, nor "nan".
local function plain_number(text: string): number?
	local n = tonumber(text)
	return if n and n - n == 0 then n else nil
end

-- A force from a word or a number; nil when it is neither.
function Sea.read_force(text: string): number?
	local n = plain_number(text)
	if n then
		return if n >= 0 and n <= 12 then n else nil
	end
	return WORDS[(string.gsub(string.lower(text), "[%s%-]+", "_"))]
end

-- A direction in degrees from a compass word, short or long, or a number.
function Sea.read_direction(text: string): number?
	local n = plain_number(text)
	if n then
		return n % 360
	end
	local plain = string.gsub(string.lower(text), "[%s%-_]+", "")
	for i = 1, 16 do
		if plain == SHORT[i] or plain == string.gsub(COMPASS[i], "%-", "") then
			return (i - 1) * 22.5
		end
	end
	return nil
end

-- The compass point nearest a direction: "south-west", or "SW" when short.
function Sea.compass(degrees: number, short: boolean?): string
	local i = math.floor(degrees % 360 / 22.5 + 0.5) % 16 + 1
	return if short then string.upper(SHORT[i]) else COMPASS[i]
end

-- The way air moves, along x and z, for a wind of this speed from this
-- direction, and the speed and direction of air moving that way.
function Sea.vector(wind: number, from: number): (number, number)
	local a = math.rad(from)
	return -math.sin(a) * wind, math.cos(a) * wind
end

function Sea.from_vector(x: number, z: number): (number, number)
	local wind = math.sqrt(x * x + z * z)
	if wind < 1e-6 then
		return 0, 0
	end
	return wind, math.deg(math.atan2(-x, z)) % 360
end

-- A gust: how many times the steady wind blows here and now, and how many
-- degrees it veers. Gusts are patches of stronger air that travel with the
-- wind, so a boat downwind meets the same one a little later and a sailor
-- can see one coming. `blown` is how many metres the air has travelled
-- since the weather began, and `gusty` is 0 for a steady wind to 1 for a
-- squally one. The same place and moment answer the same on every machine.
function Sea.gust(x: number, z: number, blown: number, from: number, gusty: number): (number, number)
	if gusty <= 0 then
		return 1, 0
	end
	local a = math.rad(from)
	local along = x * -math.sin(a) + z * math.cos(a) - blown
	local across = x * math.cos(a) + z * math.sin(a)
	-- Patches about 90 m long and 55 m wide, with small ones in them.
	local big = math.noise(along / 90, across / 55, blown / 500)
	local small = math.noise(along / 26 + 31.7, across / 19 - 8.3, blown / 120)
	local n = clamp(big * 1.5 + small * 0.55, -1, 1)
	local strength = 1 + gusty * (if n > 0 then n * 0.65 else n * 0.4)
	local veer = gusty * 16 * clamp(math.noise(along / 120 - 77.1, across / 80 + 4.4, blown / 600) * 1.8, -1, 1)
	return strength, veer
end

-- The wind a moving boat feels: the true wind (x, z) less its own way
-- through the air. Answers the speed, and the angle it comes from off the
-- bow, positive to starboard (90 is square on the right side, 180 dead
-- astern), for a boat pointing along `heading`.
function Sea.apparent(wind_x: number, wind_z: number, way_x: number, way_z: number, heading: number): (number, number)
	local speed, from = Sea.from_vector(wind_x - way_x, wind_z - way_z)
	return speed, Sea.turn(from - heading)
end

-- What sailors call a boat's angle to the wind.
function Sea.point_of_sail(angle: number, closest: number?): string
	local a = math.abs(Sea.turn(angle))
	if a < (closest or 40) then
		return "in irons"
	elseif a < 58 then
		return "close-hauled"
	elseif a < 80 then
		return "close reach"
	elseif a < 105 then
		return "beam reach"
	elseif a < 155 then
		return "broad reach"
	end
	return "running"
end

-- Weather plans ----------------------------------------------------------
--
-- A plan is a list of weathers in plain words, one after another:
--
--   calm 60, breeze 120 from west, storm 180 from south-west with lightning, fresh 90, repeat
--
-- Each has a force (a word or 0 to 12), how many seconds it lasts, and may
-- say where the wind comes `from` and add `with lightning`, `with rain`,
-- `with fog` (joined by `and`) or `dry`. A direction not given stays as it was. `repeat` at
-- the end goes round again; without it the last weather stays.

export type Weather = { force: number, seconds: number, from: number?, lightning: boolean, rain: number?, fog: boolean }
export type Plan = { steps: { Weather }, again: boolean, seconds: number }

Sea.MAX_STEPS = 24

-- Reads a plan; answers nil and what is wrong with it, in plain words.
function Sea.read_plan(text: string): (Plan?, string?)
	local steps: { Weather } = {}
	local again = false
	local seconds = 0
	for part in string.gmatch(text .. ",", "%s*([^,\n;]*)[,\n;]") do
		local line = string.lower(string.match(part, "^(.-)%s*$") :: string)
		if line == "" then
			continue
		end
		if again then
			return nil, "`repeat` goes at the end of the plan."
		end
		if line == "repeat" then
			again = true
			continue
		end
		local words = string.split(string.gsub(line, "%s+", " ") :: any, " ")
		local step: Weather = { force = 0, seconds = 60, from = nil, lightning = false, rain = nil, fog = false }
		-- The force: as many words as make one, longest first.
		local at = 0
		for take = math.min(2, #words), 1, -1 do
			local force = Sea.read_force(table.concat(words, " ", 1, take))
			if force then
				step.force = force
				at = take + 1
				break
			end
		end
		if at == 0 then
			return nil, `"{part}" doesn't start with a weather. Use a word such as calm, breeze, gale or storm, or a force from 0 to 12.`
		end
		while at <= #words do
			local word = words[at]
			if word == "from" then
				local from = Sea.read_direction(words[at + 1] or "")
				if not from then
					return nil, `"{part}" needs a direction after "from", such as west or 270.`
				end
				step.from = from
				at += 2
			elseif word == "lightning" or word == "thunder" then
				step.lightning = true
				at += 1
			elseif word == "rain" then
				step.rain = math.max(0.4, Sea.at_force(step.force, "rain"))
				at += 1
			elseif word == "dry" then
				step.rain = 0
				at += 1
			elseif word == "fog" then
				step.fog = true
				at += 1
			elseif word == "with" or word == "and" or word == "for" or word == "s" or word == "seconds" then
				at += 1
			elseif word == "minutes" or word == "minute" then
				step.seconds *= 60
				at += 1
			elseif plain_number(word) then
				step.seconds = plain_number(word) :: number
				at += 1
			else
				return nil, `"{word}" in "{part}" isn't something a plan can say. Try: storm 120 from west with lightning.`
			end
		end
		if step.seconds < 1 or step.seconds > 36000 then
			return nil, `"{part}" must last from 1 to 36000 seconds.`
		end
		seconds += step.seconds
		table.insert(steps, step)
		if #steps > Sea.MAX_STEPS then
			return nil, `A plan holds up to {Sea.MAX_STEPS} weathers.`
		end
	end
	if #steps == 0 then
		return nil, "Write at least one weather, such as: breeze 120 from west."
	end
	return { steps = steps, again = again, seconds = seconds }, nil
end

-- The word a plan is written with for each whole force, one that reads back
-- as the same force.
local PLAIN = {
	[0] = "calm", "light air", "light", "gentle", "breeze", "fresh", "strong", "near gale", "gale", "severe", "storm", "violent", "hurricane",
}

-- A plan written back in its own words, the same however it was typed.
-- `numbers` writes forces and directions as numbers, which is shorter.
function Sea.write_plan(plan: Plan, numbers: boolean?): string
	local parts = {}
	for _, step in plan.steps do
		local force = if numbers then nil else PLAIN[step.force]
		local text = `{force or string.format("%g", step.force)} {string.format("%g", step.seconds)}`
		if step.from then
			local point = step.from / 22.5
			local named = not numbers and point % 1 == 0
			text ..= ` from {if named then COMPASS[point % 16 + 1] else string.format("%g", step.from)}`
		end
		local brings = {}
		if step.lightning then
			table.insert(brings, "lightning")
		end
		if step.rain and step.rain > 0 then
			table.insert(brings, "rain")
		end
		if step.fog then
			table.insert(brings, "fog")
		end
		if #brings > 0 then
			text ..= " with " .. table.concat(brings, " and ")
		end
		if step.rain and step.rain <= 0 then
			text ..= " dry"
		end
		table.insert(parts, text)
	end
	if plan.again then
		table.insert(parts, "repeat")
	end
	return table.concat(parts, ", ")
end

export type Now = {
	force: number,
	wind: number,
	from: number,
	sea: number,
	waves: number,
	cloud: number,
	rain: number,
	clear: number,
	lightning: boolean,
	word: string,
	step: number,
	left: number,
	next_word: string?,
	next_force: number?,
	easing: number,
}

-- Which step a moment falls in, how long into it, and whether the plan has
-- gone round to be there.
local function step_at(plan: Plan, seconds: number): (number, number, boolean)
	local t = math.max(seconds, 0)
	local round = false
	if plan.again then
		round = t >= plan.seconds
		t %= plan.seconds
	end
	for i, step in plan.steps do
		if t < step.seconds or i == #plan.steps then
			return i, t, round
		end
		t -= step.seconds
	end
	return #plan.steps, t, round
end

-- The way the wind comes from in a step: its own, or the last one said.
local function from_at(plan: Plan, index: number, start_from: number, round: boolean): number
	for i = index, 1, -1 do
		local from = plan.steps[i].from
		if from then
			return from
		end
	end
	if round then
		for i = #plan.steps, 1, -1 do
			local from = plan.steps[i].from
			if from then
				return from
			end
		end
	end
	return start_from
end

local function step_rain(step: Weather): number
	return step.rain or Sea.at_force(step.force, "rain")
end

local function step_clear(step: Weather): number
	return if step.fog then 0 else Sea.at_force(step.force, "clear")
end

-- How far a person sees through air this `clear` (0 to 1), in metres: past
-- 9 km on a clear day, about 700 m in a gale, 150 m in a hurricane's spray
-- and 90 m in fog.
function Sea.sight(clear: number): number
	return 90 * 100 ^ math.clamp(clear, 0, 1)
end

-- The world's fog_density for air this `clear`, which hides nearly
-- everything 1.7 / density metres off; nil on a clear day.
function Sea.fog(clear: number): number?
	return if clear < 0.98 then 1.7 / Sea.sight(clear) else nil
end

-- The weather a plan has at a moment. Each weather builds over the first
-- `ease` seconds of its step (a third of the step at most), so a storm
-- rolls in rather than switching on.
function Sea.now(plan: Plan, seconds: number, start_from: number, ease: number): Now
	local i, t, round = step_at(plan, seconds)
	local step = plan.steps[i]
	local count = #plan.steps
	local before = if i > 1 then i - 1 elseif round then count else i
	local span = math.min(ease, step.seconds / 3)
	local k = if before == i or span <= 0 then 1 else clamp(t / span, 0, 1)
	k = k * k * (3 - 2 * k)
	local old = plan.steps[before]
	local force = mix(old.force, step.force, k)
	local old_from = from_at(plan, before, start_from, round and before <= i)
	local from = (old_from + Sea.turn(from_at(plan, i, start_from, round) - old_from) * k) % 360
	local after = if i < count then plan.steps[i + 1] elseif plan.again and count > 1 then plan.steps[1] else nil
	return {
		force = force,
		wind = Sea.wind_of(force),
		from = from,
		sea = Sea.at_force(force, "sea"),
		waves = Sea.at_force(force, "waves"),
		cloud = Sea.at_force(force, "cloud"),
		rain = mix(step_rain(old), step_rain(step), k),
		clear = mix(step_clear(old), step_clear(step), k),
		lightning = step.lightning and k > 0.6,
		word = Sea.word(force),
		step = i,
		left = if after then math.max(step.seconds - t, 0) else 0,
		next_word = if after then Sea.word(after.force) else nil,
		next_force = if after then after.force else nil,
		easing = k,
	}
end

return Sea
