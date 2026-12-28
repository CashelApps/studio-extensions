-- Fills the Dockyard's weather plan: with a ready-made weather, with words,
-- or with what the game's own weather does now. It changes no game.

local kit = require("./shared")
local Forecast = require("./forecast")
local Sea = require("game/sea")

function run(input)
	local args = input.arguments
	local words, name, set = args.plan, "Your plan", {}
	if args.ready then
		local one = Forecast.ready(args.ready)
		if not one then
			local names = {}
			for _, each in Forecast.READY do
				table.insert(names, each.id)
			end
			error(`There is no weather called {args.ready}. The ready-made ones are {table.concat(names, ", ")}.`, 0)
		end
		words, name, set = one.plan, one.name, { waves = one.waves }
	elseif not words then
		local _, _, settings = kit.weather()
		if not settings then
			error("The game has no weather plan yet. Pick a ready-made one.", 0)
		end
		words, name = settings.plan or "breeze 180 from west, fresh 120, breeze 180, repeat", "The game's weather"
		for _, key in { "from", "gusty", "ease", "waves", "sky", "lightning_every" } do
			set[key] = settings[key]
		end
	end
	local plan, wrong = Sea.read_plan(words)
	if not plan then
		error(wrong, 0)
	end
	local show = { weather_steps = Forecast.rows(plan), weather_again = plan.again, weather_from = if set.from then set.from else nil }
	for _, key in { "gusty", "ease", "waves", "sky", "lightning_every" } do
		if set[key] ~= nil then
			show["weather_" .. key] = set[key]
		end
	end
	kit.show(show)
	return { says = `{name} is on the page: {Sea.write_plan(plan)}. Change what you like, then put it in the game.`, plan = Sea.write_plan(plan), page = "weather" }
end
