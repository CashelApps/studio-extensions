-- Puts a weather plan on the game's water: the Weather page's, or one in
-- words. `take_away` leaves the wind and the waves as they are set.

local kit = require("./shared")
local yard = require("./yard")
local harbour = require("./harbour")
local Forecast = require("./forecast")
local Sea = require("game/sea")

function run(input)
	local args = input.arguments
	local id, behaviour = kit.weather()
	if args.take_away then
		if not id then
			return { says = "The game has no weather plan to take away." }
		end
		studio.apply_game_edits({ edits = { { edit = "detach_behaviour", object = id, behaviour = behaviour } }, reason = "Take the weather away" })
		return { says = "The weather plan is gone: the wind and waves stay as they are set." }
	end
	local words, wrong = args.plan, nil
	if not words then
		words, wrong = Forecast.words(args.weather_steps, args.weather_again)
	end
	local plan = nil
	if words then
		plan, wrong = Sea.read_plan(words)
	end
	if not plan then
		error(wrong, 0)
	end
	words = Sea.write_plan(plan)
	if #words > Forecast.MOST then
		error("That plan is too long for the game to keep: take a weather or two out.", 0)
	end
	harbour.parts(args.trial)
	local waters = kit.waters()
	if #waters == 0 then
		error("This game has no water to blow over. Press Add a sea (or run add_sea) first.", 0)
	end
	local w = yard.writer()
	if not id then
		-- The biggest water holds it; it raises the waves of all of them.
		local best = waters[1]
		for _, water in waters do
			if (water.kind == "ocean") ~= (best.kind == "ocean") then
				best = if water.kind == "ocean" then water else best
			elseif water.half_x * water.half_z > best.half_x * best.half_z then
				best = water
			end
		end
		id, behaviour = best.id, "boats_weather"
		table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = behaviour, kind = kit.WEATHER })
	end
	local settings = { plan = words }
	for _, key in { "from", "gusty", "ease", "waves", "sky", "lightning_every" } do
		settings[key] = args["weather_" .. key]
	end
	w:give(id, behaviour, settings)
	studio.apply_game_edits({ edits = w.edits, reason = "Set the weather" })
	local told = Forecast.told(plan, args.weather_from or 270, args.weather_waves or 0.5)
	local names = {}
	for _, one in told do
		table.insert(names, string.lower(one.weather))
	end
	return { says = `The game's weather is now {table.concat(names, ", then ")}{if plan.again then ", round and round" else ", and the last one stays"}.`, plan = words }
end
