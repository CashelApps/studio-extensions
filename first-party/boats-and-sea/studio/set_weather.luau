-- Puts a weather plan on the game's water: the Weather page's, or one in
-- words. `take_away` leaves the wind and the waves as they are set.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local Forecast = require("./forecast")
local float = require("./float")
local stage = require("./stage")
local Hulls = require("game/hulls")
local Sea = require("game/sea")

-- On the stage: the moment of the plan the page is at, round the first boat
-- of the scene it starts in, or a sloop put there to ride it. It goes on from that moment
-- when it plays.
local function try(w, args, plan)
	local from, waves = args.weather_from or 270, args.weather_waves or 0.5
	local now, says, words = Forecast.moment(plan, args.weather_at or 0, from, args.weather_ease or 30, waves)
	harbour.sky(w, now, waves, args.weather_sky ~= false)
	local at, long
	stage.lens(harbour.lens())
	local first, boat = kit.start_scene().id, nil
	for _, one in place.boats(nil) do
		if not one.scene or one.scene == first then
			boat = one
			break
		end
	end
	if boat then
		at, long = { boat.x, boat.y, boat.z }, boat.long
	else
		local d = Hulls.make("sloop", {})
		local berth, scene = float.berth(d, d.length * 2)
		at, long = { berth.x, berth.water.level + yard.height(d), berth.z }, d.length
		float.build(w, d, { position = at, rotation = { 0, -berth.heading, 0 } }, scene, { moors = false })
	end
	long = math.max(long, 4)
	local others = place.boats(boat and boat.id)
	local toward = place.sight(at[1], at[3], long * 2.5, now.from + 60, others)
	local drawings, look = stage.weather(at, long, now.from, words, toward)
	return Forecast.write(Forecast.rest(plan, now)), { says = says, drawings = drawings, look = look }
end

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
	words, wrong = Forecast.write(plan)
	if not words then
		error(wrong, 0)
	end
	harbour.parts(args.trial)
	local waters = kit.waters()
	if #waters == 0 then
		error("This game has no water to blow over. Press Add a sea (or run add_sea) first.", 0)
	end
	local w = yard.writer()
	if not id then
		-- The biggest water holds it; it raises the waves of all of them.
		id, behaviour = place.widest(waters).id, "boats_weather"
		table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = behaviour, kind = kit.WEATHER })
	end
	local tried = nil
	if args.trial then
		words, tried = try(w, args, plan)
	end
	local settings = { plan = words }
	for _, key in { "from", "gusty", "ease", "waves", "sky", "lightning_every" } do
		settings[key] = args["weather_" .. key]
	end
	w:give(id, behaviour, settings)
	studio.apply_game_edits({ edits = w.edits, reason = "Set the weather" })
	if tried then
		return tried
	end
	local told = Forecast.told(plan, args.weather_from or 270, args.weather_waves or 0.5)
	local names = {}
	for _, one in told do
		table.insert(names, string.lower(one.weather))
	end
	return { says = `The game's weather is now {table.concat(names, ", then ")}{if plan.again then ", round and round" else ", and the last one stays"}.`, plan = words }
end
