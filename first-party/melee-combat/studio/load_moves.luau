-- The load-moves tool: opens a fighter's moves, a Weapon's, a style's or a
-- move set in words as a drawing in the combo editor.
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
	-- What a fighter holds may bring the moves, and then they are the
	-- Weapon's to change.
	local weapon = if f.brings then f.holds else nil
	local id = if weapon then weapon.id else f.id or if f.own then "moves" else "style_" .. f.style
	local name = if weapon then weapon.name else f.name
	local graph = Moves.graph(f.set, id, name)
	local kept = studio.read_panel({ part = Common.EDITOR })
	local graphs = { graph }
	for _, other in ipairs(type(kept) == "table" and kept.graphs or {}) do
		if other.id ~= id and #graphs < KEPT then
			graphs[#graphs + 1] = other
		end
	end
	studio.write_panel({ part = Common.EDITOR, state = { graphs = graphs } })
	local title = "Opened " .. name .. if weapon and f.id then ", which " .. f.name .. " holds" else ""
	local more = #f.set.order .. " moves. Change them, then press Check and play."
	local shown = {
		fighter = f.id,
		weapon = if weapon then weapon.id else "",
		weapon_name = if weapon then weapon.name else "",
		moves = f.text,
		words = f.text,
		notes = {},
	}
	if f.style and not f.id and not f.own and not weapon then
		shown.open_style = f.style
	end
	Common.said(shown, "checked", "info", title, more)
	Common.show(Common.BAR, shown)
	return { graph = id, says = title .. ": " .. more, page = "combos" }
end
