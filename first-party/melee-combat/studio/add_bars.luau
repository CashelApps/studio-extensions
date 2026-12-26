-- The add-bars tool: health and stamina, the rival's health and a combo
-- counter, added to the game's HUD as one marked block in a look to start
-- from. Its colours, corners and font are CSS variables on the block, so
-- the game's theme or the assistant restyles it. Pressing again replaces
-- the block and leaves the rest of the HUD as it is.
local Bars = require("./bars")
local Common = require("./common")

function run(input)
	local bars = Bars.wanted(input.arguments or {})
	local edit = Bars.edit(bars)
	local title, status = "The HUD already has these bars.", "info"
	if edit then
		studio.apply_game_edits({ edits = { edit }, reason = "Add the fight bars" })
		title, status = (if bars.replaced then "Changed" else "Added") .. " the fight bars.", "success"
	end
	local more = "They show " .. Common.list_of(bars.shows) .. " of whoever plays a fighter. "
		.. "Their colours, corners and font are the --mc- variables at the top of the block in the HUD."
	Common.show(Common.PANEL, Common.said({}, "bars", status, title, more))
	return { says = title .. " " .. more }
end
