-- Works out how the digging plays: what each tool earns and where, how
-- long until the next one, and what digs each ore. Changes nothing.
local Figures = require("./figures")
local Kit = require("./kit")
local World = require("./world")

function run(input)
	local read = World.read(Kit.given(input.arguments or {}, "land"))
	if read.site == nil and read.layers == "" and read.veins == "" then
		-- With nothing in them, the lists its page draws are still there to read.
		return {
			says = "There's nothing to balance yet: put a world in the game with use_world, or lay its ground with set_ground.",
			empty = true,
			climb = {},
			waits = {},
			depths = {},
			has_depths = false,
			whole = "",
			ores = {},
			has_ores = false,
			sells = false,
			deepest = "",
		}
	end
	local figures = Figures.of(read)
	local climb = Figures.climb(figures)
	local ores = Figures.ores(figures)
	local lines = {}
	for _, row in climb.rows do
		if row.pace == "Earns nothing" then
			table.insert(lines, `{row.tool} earns nothing: no ground it digs is worth money.`)
		else
			table.insert(
				lines,
				(if figures.blocks then `{row.tool} earns at least {Kit.figure(row.earns)} a minute, on {row.depth}` else `{row.tool} earns most at {row.depth}, about {Kit.figure(row.earns)} a minute`)
					.. (if row.after ~= "" then `; {row.wait} of that buys {row.after}.` else ".")
			)
		end
	end
	if figures.blocks and climb.whole > 0 then
		table.insert(lines, "That leaves ore out, since the game's own scripts say how often it turns up: the more players find, the faster they earn.")
	end
	if climb.whole > 0 then
		table.insert(lines, `Every tool and bag: about {Kit.minutes(climb.whole)} of digging, on top of the walking.`)
	end
	for _, ore in ores do
		table.insert(
			lines,
			`{ore.ore}: {ore.lies}, gives {ore.gives} worth {Kit.figure(ore.worth)}, dug by {ore.tool}`
				.. (if ore.state == "Found" then ` in {Kit.figure(ore.seconds)} s a bite.` else ".")
		)
	end
	return {
		says = table.concat(lines, "\n"),
		empty = false,
		climb = climb.rows,
		waits = climb.waits,
		depths = climb.depths,
		has_depths = #climb.depths > 0,
		whole = if climb.whole > 0 then Kit.minutes(climb.whole) else "no money to earn",
		ores = ores,
		has_ores = #ores > 0,
		sells = climb.whole > 0,
		deepest = Figures.metres(figures.deepest),
	}
end
