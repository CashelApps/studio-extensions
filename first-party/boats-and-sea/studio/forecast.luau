-- Weather plans as the Dockyard's Weather page keeps them: a list of rows a
-- person fills in, the plan's own words, and the ready-made ones. Plain
-- rules, touching no game.

local Sea = require("game/sea")

local Forecast = {}

Forecast.MOST = 384

-- What a row says for how hard it blows: "6 strong", short enough for its box.
Forecast.FORCES = {}
for force = 0, 12 do
	table.insert(Forecast.FORCES, `{force} {string.gsub(Sea.FORCES[force].word, " breeze$", "")}`)
end

-- Where the wind comes from in a row.
Forecast.SAME = "as it was"
Forecast.WAYS = { Forecast.SAME, "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

-- What a row brings with its wind.
Forecast.BRINGS = { "its usual sky", "rain", "thunder, rain", "thunder", "a dry sky", "fog" }

-- Ready-made weathers: a name, what it is like to sail in, and its plan.
Forecast.READY = {
	{ id = "calm", name = "Calm bay", about = "Glassy water and a light air, for a gentle game.", waves = 0.4, plan = "light 240 from west, light air 120, repeat" },
	{ id = "trade", name = "Trade winds", about = "A steady warm breeze from the east that never drops.", waves = 0.6, plan = "fresh 300 from east dry, breeze 180 dry, repeat" },
	{ id = "changeable", name = "Changeable", about = "Sun, showers and squalls that swing the wind about.", waves = 0.6, plan = "breeze 150 from west, strong 60 from north-west with rain, fresh 120 from west, near gale 45 from north-west with rain, repeat" },
	{ id = "squall", name = "Squall line", about = "A fair day broken by a wall of wind and rain.", waves = 0.6, plan = "gentle 120 from south, gale 75 from north-west with lightning and rain, breeze 180 from west, repeat" },
	{ id = "building", name = "Building storm", about = "Every few minutes worse, until it breaks over you.", waves = 0.7, plan = "breeze 90 from south-west, strong 90, gale 120 from west, storm 240 from north-west with lightning, gale 90, breeze 120" },
	{ id = "fog", name = "Fog bank", about = "Hardly a wind and hardly a view.", waves = 0.4, plan = "light 180 from south-east with fog, gentle 120, repeat" },
	{ id = "hurricane", name = "Hurricane", about = "The worst sea there is, with the eye in the middle.", waves = 0.8, plan = "gale 60 from south-east with rain, hurricane 180 from east with lightning, light air 60 dry, hurricane 180 from west with lightning, gale 90" },
}

-- The ready-made weather called `id`, or nil.
function Forecast.ready(id)
	for _, one in Forecast.READY do
		if one.id == id then
			return one
		end
	end
	return nil
end

-- One row as a step of a plan.
local function step(row)
	local force = tonumber(string.match(tostring(row.weather or ""), "^%s*([%d%.]+)")) or Sea.read_force(tostring(row.weather or "")) or 4
	local brings = row.brings or Forecast.BRINGS[1]
	local wet = brings == "rain" or brings == "thunder, rain"
	return {
		force = math.clamp(force, 0, 12),
		seconds = math.clamp(math.floor((tonumber(row.minutes) or 2) * 60 + 0.5), 1, 36000),
		from = if row.from == nil or row.from == Forecast.SAME then nil else Sea.read_direction(row.from),
		lightning = brings == "thunder" or brings == "thunder, rain",
		rain = if wet then math.max(0.4, Sea.at_force(force, "rain")) elseif brings == "a dry sky" then 0 else nil,
		fog = brings == "fog",
	}
end

-- A plan in words short enough for the game to keep: in words where they
-- fit, else with its forces and directions as numbers.
function Forecast.write(plan)
	local words = Sea.write_plan(plan)
	if #words > Forecast.MOST then
		words = Sea.write_plan(plan, true)
	end
	if #words > Forecast.MOST then
		return nil, "That plan is too long for the game to keep: take a weather or two out."
	end
	return words, nil
end

-- The rows of the page as a plan's words; nil and why when there are none
-- or too many.
function Forecast.words(rows, again)
	if type(rows) ~= "table" or #rows == 0 then
		return nil, "Add a weather to the plan first, or pick a ready-made one."
	end
	if #rows > Sea.MAX_STEPS then
		return nil, `A plan holds up to {Sea.MAX_STEPS} weathers.`
	end
	local steps, seconds = {}, 0
	for _, row in rows do
		local one = step(row)
		seconds += one.seconds
		table.insert(steps, one)
	end
	return Forecast.write({ steps = steps, again = again ~= false, seconds = seconds })
end

local function way(from)
	if not from then
		return Forecast.SAME
	end
	return Forecast.WAYS[math.floor(from % 360 / 45 + 0.5) % 8 + 2]
end

-- A plan as the page's rows.
function Forecast.rows(plan)
	local rows = {}
	for _, one in plan.steps do
		local brings = Forecast.BRINGS[1]
		if one.fog then
			brings = "fog"
		elseif one.lightning then
			brings = if one.rain and one.rain > 0 then "thunder, rain" else "thunder"
		elseif one.rain then
			brings = if one.rain > 0 then "rain" else "a dry sky"
		end
		table.insert(rows, {
			weather = Forecast.FORCES[math.floor(one.force + 0.5) + 1],
			minutes = math.floor(one.seconds / 60 * 100 + 0.5) / 100,
			from = way(one.from),
			brings = brings,
		})
	end
	return rows
end

local function round(x, by)
	return math.floor(x * by + 0.5) / by
end

-- The plan as a chart: how hard it blows in knots, its gusts and how high
-- the waves stand, minute by minute, with where each weather starts.
function Forecast.chart(plan, from, ease, waves, gusty)
	local rows = {}
	local count = math.clamp(#plan.steps * 12, 36, 120)
	for i = 0, count do
		local at = plan.seconds * i / count
		local now = Sea.now(plan, math.min(at, plan.seconds - 0.01), from, ease)
		table.insert(rows, {
			minute = round(at / 60, 100),
			knots = round(Sea.knots(now.wind), 1),
			gusts = round(Sea.knots(now.wind * (1 + gusty * 0.5)), 1),
			waves = round(now.waves * waves, 100),
		})
	end
	return rows
end

-- One moment of the plan, `share` of 100 of the way through it: what the
-- behaviour would be playing then (Sea.now's), and it in words.
function Forecast.moment(plan, share, from, ease, waves)
	local at = math.min(plan.seconds * math.clamp(share, 0, 100) / 100, plan.seconds - 0.01)
	local now = Sea.now(plan, at, from, ease)
	local sky = {}
	if now.lightning then
		table.insert(sky, "lightning")
	end
	if now.rain > 0.05 then
		table.insert(sky, "rain")
	end
	if plan.steps[now.step].fog then
		table.insert(sky, "fog")
	end
	local high = round(now.waves * waves, 10)
	local word = string.upper(string.sub(now.word, 1, 1)) .. string.sub(now.word, 2)
	local wind = `{math.floor(Sea.knots(now.wind) + 0.5)} kn from {string.upper(Sea.compass(now.from, true))}`
	return now, `{if at < 90 then `{math.floor(at + 0.5)} s` else `{round(at / 60, 10)} min`} in: {word}{if #sky > 0 then " with " .. table.concat(sky, " and ") else ""}, {wind}, {if high < 0.05 then "flat water" else `waves of {high} m`}.`, `{word}, {wind}`
end

-- The rest of the plan after `now`, for a try-out to play on from there.
function Forecast.rest(plan, now)
	local steps, seconds = {}, 0
	local count = #plan.steps
	for i = 0, if plan.again then count - 1 else count - now.step do
		local one = table.clone(plan.steps[(now.step - 1 + i) % count + 1])
		if i == 0 then
			one.from = math.floor(now.from + 0.5) % 360
			if now.left > 0 then
				one.seconds = math.max(math.floor(now.left), 5)
			end
		end
		seconds += one.seconds
		table.insert(steps, one)
	end
	return { steps = steps, again = plan.again, seconds = seconds }
end

-- The weathers of a plan told one by one.
function Forecast.told(plan, from, waves)
	local out = {}
	local blows, at = from, 0
	for i, one in plan.steps do
		blows = one.from or blows
		local knots = math.floor(Sea.knots(Sea.wind_of(one.force)) + 0.5)
		local high = round(Sea.at_force(one.force, "waves") * waves, 10)
		local sky = {}
		if one.lightning then
			table.insert(sky, "lightning")
		end
		if (one.rain or Sea.at_force(one.force, "rain")) > 0.05 then
			table.insert(sky, "rain")
		end
		if one.fog then
			table.insert(sky, "fog")
		end
		local word = Sea.word(one.force)
		table.insert(out, {
			index = i,
			weather = string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2),
			force = one.force,
			starts = if at < 90 then `{math.floor(at + 0.5)} s` else `{round(at / 60, 10)} min`,
			wind = `{knots} kn from {string.upper(Sea.compass(blows, true))}`,
			seas = if high < 0.05 then "flat" else `{high} m`,
			what = if #sky > 0 then `{string.upper(string.sub(word, 1, 1))}{string.sub(word, 2)}, {table.concat(sky, " and ")}` else string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2),
			sky = if #sky > 0 then table.concat(sky, ", ") elseif Sea.at_force(one.force, "cloud") > 0.6 then "overcast" else "fair",
			tone = if one.force >= 8 then "Rough" elseif one.force >= 6 then "Lively" else "Easy",
		})
		at += one.seconds
	end
	return out
end

return Forecast
