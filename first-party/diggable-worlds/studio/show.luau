-- Fills the popup from a world of digging words: its lists, the cut-away
-- of its ground in the colours the game draws, and its colour key.
local Figures = require("./figures")
local Kit = require("./kit")
local Page = require("./page")

local Show = {}

-- The cut-away's own size; the board scales it to fit.
local WIDE, HIGH = 720, 560

--- The values that draw `figures` as the cut-away `board` ("cut" or
--- "inside"), with `drawing` in place of the ground's own when given.
function Show.board(shown, board: string, drawing, swatches, lines: { string })
	local drawn = (tonumber(shown[board .. "_drawn"]) or 0) + 1
	return {
		[board .. "_drawn"] = drawn,
		[board .. "_items"] = {
			{
				id = "ground",
				kind = "drawing",
				text = "The ground, cut open",
				x = 0,
				y = 0,
				w = drawing.w,
				h = drawing.h,
				draw = drawing,
			},
		},
		[board .. "_key"] = { swatches = swatches, lines = lines },
		[board .. "_view"] = { fit = true, request = tostring(drawn) },
	}
end

--- The popup's values that show the cut-away of `figures`.
function Show.cut(shown, figures)
	local drawing, swatches =
		Figures.draw(figures, { w = WIDE, h = HIGH, words = true, seed = 7, person = true })
	local lines = { Figures.layers(figures) }
	for _, ore in Figures.ores(figures) do
		if #lines < 20 then
			table.insert(lines, `{ore.ore}: {ore.lies}, {ore.tool}`)
		end
	end
	return Show.board(shown, "cut", drawing, swatches, lines)
end

--- Fills the lists and draws the cut-away of `read`, the same words
--- `World.read` answers. `extra` goes in with them.
function Show.world(read, figures, extra)
	local values = Page.fill({
		layers = read.layers,
		veins = read.veins,
		ground = read.ground,
		tools = read.tools,
		bags = read.bags,
		surface = read.surface,
		blocks = figures.blocks,
	})
	for key, value in Show.cut(Kit.shown(), figures) do
		values[key] = value
	end
	for key, value in extra or {} do
		values[key] = value
	end
	Kit.show(values)
end

return Show
