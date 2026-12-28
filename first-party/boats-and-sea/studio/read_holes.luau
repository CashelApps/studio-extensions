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
	local run_, bail = Dock.holed(k, args)
	local frame = Dock.moment(run_, args.hole_at or 50)
	local minutes = run_.seconds > 180
	local rows = {}
	local every = math.max(1, math.floor(#run_.frames / 60))
	for i, one in run_.frames do
		if i % every == 1 or every == 1 or i == #run_.frames then
			table.insert(rows, { time = math.floor((if minutes then one.seconds / 60 else one.seconds) * 100 + 0.5) / 100, water = math.floor(one.water / run_.all * 1000 + 0.5) / 10 })
		end
	end
	-- How full each hold is at the page's moment, from the bow.
	local full = {}
	for i, share in frame.holds do
		full[i] = {
			tone = if share > 0.66 then "error" elseif share > 0.02 then "warning" else "neutral",
			label = if d.holds == 1 then "The hull" elseif i == 1 then "Hold 1, the bow" elseif i == d.holds then `Hold {i}, the stern` else `Hold {i}`,
			full = math.floor(math.clamp(share, 0, 1) * 100 + 0.5),
		}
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
		hole = hole, ends = end_words, tone = tone, holds = full, filling = rows,
		unit = if minutes then "Minutes" else "Seconds",
		now = `After {Dock.lasting(frame.seconds)}: {Dock.kilograms(frame.water)} aboard`,
		pump = if bail > 0 then `Pump and people clear up to {Dock.kilograms(bail)} a second.` else "Nothing pumps it out.",
	}
end
