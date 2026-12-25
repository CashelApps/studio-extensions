-- What the Dockyard's Weather page shows: the plan on it as charts and
-- words, and the weather the game has now. It reads and changes nothing.

local kit = require("./shared")
local Forecast = require("./forecast")
local Sea = require("game/sea")

function run(input)
	local args = input.arguments
	local waters = kit.waters()
	local id, _, settings = kit.weather()
	local answer = {
		water = #waters > 0,
		dry = #waters == 0,
		has = id ~= nil,
		game = if not id then "The game has no weather plan yet: its wind and waves stay as they are set."
			else `The game plays: {settings.plan or "its first plan"}.`,
	}
	local words, wrong = args.plan, nil
	if not words and not args.weather_steps and id then
		-- Asked with no plan at all: the one the game plays.
		words = settings.plan
		args = {
			weather_from = settings.from, weather_waves = settings.waves, weather_ease = settings.ease, weather_gusty = settings.gusty,
		}
	elseif not words then
		words, wrong = Forecast.words(args.weather_steps, args.weather_again)
	end
	local plan = nil
	if words then
		plan, wrong = Sea.read_plan(words)
	end
	if not plan then
		answer.empty = true
		answer.says = wrong
		answer.chart, answer.steps, answer.now = {}, {}, ""
		return answer
	end
	local from, waves = args.weather_from or 270, args.weather_waves or 0.5
	local told = Forecast.told(plan, from, waves)
	answer.plan = Sea.write_plan(plan)
	answer.any = true
	answer.chart = Forecast.chart(plan, from, args.weather_ease or 30, waves, args.weather_gusty or 0.4)
	answer.steps = told
	local _, words_now = Forecast.moment(plan, args.weather_at or 0, from, args.weather_ease or 30, waves)
	answer.now = words_now
	local worst = 1
	for i, one in plan.steps do
		if one.force > plan.steps[worst].force then
			worst = i
		end
	end
	local minutes = math.floor(plan.seconds / 6 + 0.5) / 10
	answer.says = `{minutes} minutes of weather{if plan.again then ", then round again" else ", and the last one stays"}. The worst is a {string.lower(told[worst].weather)}: {told[worst].wind}, with {if told[worst].seas == "flat" then "flat water" else "waves of about " .. told[worst].seas}.`
	return answer
end
