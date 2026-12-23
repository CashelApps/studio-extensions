-- How the boat on the Dockyard stands up to a lean: the drawing of it
-- leaned over, how hard it comes back at each lean, and where a gust on
-- all its sail would hold it.

local kit = require("./shared")
local Dock = require("./dock")
local Sea = require("game/sea")

function run(input)
	local args = input.arguments
	local d = kit.design(args, Dock)
	local k = Dock.know(d)
	local heel = args.heel or 25
	local force = args.wind_force or 5
	local leaning = Dock.leaning(k, heel)
	local rows, rest = Dock.righting(k, force)
	local arm = leaning.arm
	local reach = Dock.metres(math.abs(arm))
	local now
	if not leaning.floats then
		now = "This boat doesn't float, so it can't stand up."
	elseif math.abs(heel) < 0.5 then
		now = "Level. Its weight and the water's lift stand one over the other."
	elseif arm > 0 then
		now = `Leaned {heel}°, the water lifts {reach} to the low side of its weight and turns it back up.`
	else
		now = `Leaned {heel}°, the water lifts {reach} to the high side of its weight and turns it right over.`
	end
	local limit
	if k.f.vanishes >= 179 then
		limit = "It comes back from any lean."
	elseif k.f.vanishes <= 0 then
		limit = "It falls over by itself."
	else
		limit = `It comes back from any lean up to {math.floor(k.f.vanishes)}°.`
	end
	local gust = ""
	if k.sails then
		gust = if rest then `A gust of force {math.floor(force + 0.5)} square on, with all its sail still up, holds it at {math.floor(rest + 0.5)}°.` else `A gust of force {math.floor(force + 0.5)} square on, with all its sail still up, knocks it flat.`
	end
	return {
		says = table.concat({ now, limit, gust }, " "),
		now = now, limit = limit, gust = gust, end_on = leaning, curve = rows, sails = k.sails,
		vanishes = math.floor(k.f.vanishes),
		wind = `Force {math.floor(force + 0.5)}, {Sea.word(force)}`,
	}
end
