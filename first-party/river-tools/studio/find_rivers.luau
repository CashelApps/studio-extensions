-- Where rivers would run: reads the land and finds the rivers its rain
-- would make, the biggest first, each from its spring to the terrain's
-- edge. The popup's Find rivers page tries it out over the whole scene,
-- where each one shows as arrows the way it runs, and Carve river's
-- `river` carves one of them. It changes nothing.

local river = require("./shared/river")

function run(input)
	local terrain = river.terrain(input)
	local set = river.settings(input)
	local rivers = river.courses(terrain)
	if #rivers == 0 then
		return {
			says = "No river would run on " .. terrain.id .. ": its ground is too flat for rain to gather. Shape hills first, or draw a river.",
			terrain = terrain.id,
			rivers = rivers,
			drawings = {},
		}
	end
	local drawings, words = {}, {}
	for i, found in ipairs(rivers) do
		for _, drawing in ipairs(river.flow_drawings(terrain, found.path, set.width, "River " .. i .. ",")) do
			table.insert(drawings, drawing)
		end
		table.insert(words, string.format(
			"River %d carries the rain of %.0f%% of the land, runs %.0f m from %s to %s and drops %.0f m.",
			i,
			found.drains * 100,
			found.length,
			river.place(found.path[1]),
			river.place(found.path[#found.path]),
			found.drop
		))
	end
	return {
		says = string.format("%d %s would run here. %s", #rivers, if #rivers == 1 then "river" else "rivers", table.concat(words, " ")),
		terrain = terrain.id,
		rivers = rivers,
		drawings = drawings,
	}
end
