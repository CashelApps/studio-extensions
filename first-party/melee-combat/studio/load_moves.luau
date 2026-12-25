-- The load-moves tool: opens a fighter's moves, a style's or a move set in
-- words as a drawing in the combo editor.
local Common = require("./common")
local Moves = require("./moves")
local Core = Common.Core

-- How many drawings the editor keeps side by side.
local KEPT = 8

function run(input)
	local f = Common.meant(input.arguments or {}, input.handed)
	if #f.set.order == 0 then
		local _, problems = Core.read(f.text)
		error("There are no moves to open. " .. (if problems[1] then problems[1].words else ""), 0)
	end
	local id = f.id or if f.own then "moves" else "style_" .. f.style
	local graph = Moves.graph(f.set, id, f.name)
	local kept = studio.read_panel({ part = Common.EDITOR })
	local graphs = { graph }
	for _, other in ipairs(type(kept) == "table" and kept.graphs or {}) do
		if other.id ~= id and #graphs < KEPT then
			graphs[#graphs + 1] = other
		end
	end
	studio.write_panel({ part = Common.EDITOR, state = { graphs = graphs } })
	local says = "Opened " .. f.name .. ": " .. #f.set.order .. " moves. Change them, then press Check and play."
	local shown = {
		fighter = f.id,
		moves = f.text,
		words = f.text,
		-- The practice holds that style's weapon and starts with every string.
		style = f.style or Core.STYLE_ORDER[1],
		string = "",
		notes = {},
	}
	Common.said(shown, "checked", "info", "Opened " .. f.name, #f.set.order .. " moves. Change them, then press Check and play.")
	Common.show(Common.BAR, shown)
	return { graph = id, says = says, page = "combos" }
end
