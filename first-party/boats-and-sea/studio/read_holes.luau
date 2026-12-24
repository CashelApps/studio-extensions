-- What a hole does to the boat on the Dockyard: its holds filling moment by
-- moment, how it settles, and whether and when it goes under.

local kit = require("./shared")
local Dock = require("./dock")

function run(input)
	local args = input.arguments
	local d = kit.design(args, Dock)
	local k = Dock.know(d)
	if not k.f.floats then
		error("This boat is too heavy to float, so there is nothing to flood. Make it lighter, wider or deeper on the Design page.", 0)
	end
	local solid = d.shape == "raft"
	local hold = math.min(args.hole_hold or 1, d.holds)
	local people = args.hole_crew or 0
	-- A pair of hands bails about half a litre a second with a bucket.
	local bail = d.pump + people * 0.5
	local run_ = Dock.flooding(k, hold, args.hole_size or 40, args.hole_low or 60, bail)
	local at = args.hole_at or 50
	local drawing, frame = Dock.holed(k, run_, at)
	local minutes = run_.seconds > 180
	local rows = {}
	local every = math.max(1, math.floor(#run_.frames / 60))
	for i, one in run_.frames do
		if i % every == 1 or every == 1 or i == #run_.frames then
			table.insert(rows, { time = math.floor((if minutes then one.seconds / 60 else one.seconds) * 100 + 0.5) / 100, water = math.floor(one.water / run_.all * 1000 + 0.5) / 10 })
		end
	end
	local where = if d.holds == 1 then "" elseif hold == 1 then " in the bow" elseif hold == d.holds then " in the stern" else " amidships"
	local end_words, tone
	if solid then
		end_words, tone = "A raft is solid, so a hole does nothing.", "success"
	elseif run_.state == "sinks" then
		end_words, tone = `Goes under in {Dock.lasting(run_.seconds)}`, "error"
	elseif run_.state == "stays dry" then
		end_words, tone = "Stays dry. The hole is above the water, or the pump keeps up with it.", "success"
	else
		end_words, tone = `Stays up with {math.floor(run_.water / run_.all * 100 + 0.5)}% of its holds full`, "warning"
	end
	local hole = `A hole of {math.floor(run_.area * 10000 + 0.5)} square centimetres{where} lets in {Dock.kilograms(run_.rate)} of water a second at first.`
	return {
		says = `{hole} {end_words}.`,
		hole = hole, ends = end_words, tone = tone, drawing = drawing, filling = rows,
		unit = if minutes then "Minutes" else "Seconds",
		now = `After {Dock.lasting(frame.seconds)}: {Dock.kilograms(frame.water)} aboard`,
		pump = if bail > 0 then `Pump and people clear up to {Dock.kilograms(bail)} a second.` else "Nothing pumps it out.",
	}
end
