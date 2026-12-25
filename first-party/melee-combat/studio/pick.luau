-- The pick tool: what a card in the popup does when it is pressed. It puts
-- the style, the Weapon or the fighter on show in the popup and changes
-- nothing else.
local Common = require("./common")
local Armoury = require("./armoury")
local Core = Common.Core

function run(input)
	local args = input.arguments or {}
	local style, fighter = Common.given(args.style), Common.given(args.fighter)
	if style and Core.STYLES[style] == nil then
		error("There is no style called " .. style .. ". Pick " .. Common.list_of(Core.STYLE_ORDER, "or") .. ".", 0)
	end
	if style then
		Common.show(Common.PANEL, { style = style })
		return { says = "Showing " .. Core.STYLES[style].label .. "." }
	end
	local page = Common.given(args.page)
	if fighter then
		local f = Common.fighter(fighter)
		Common.show(Common.PANEL, { fighter = fighter, from = "fighter" })
		return { says = "Showing " .. f.name .. ".", page = page }
	elseif Common.given(args.weapon) then
		local weapon = Armoury.need(args.weapon)
		Common.show(Common.PANEL, { weapon = weapon.id, from = if page == "frames" then "weapon" else nil })
		return { says = "Showing " .. weapon.name .. ".", page = page }
	elseif page then
		return { says = "Opened " .. page .. ".", page = page }
	end
	error("Name a style, a fighter, a Weapon or a page to show.", 0)
end
