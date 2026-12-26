-- The pick tool: what a card, a row or a button in the popup does when it
-- is pressed. It puts a style, a fighter, a Weapon, some moves or a blow on
-- show in the popup, or opens a page, and changes nothing in the game. The
-- person sees it beside the button they pressed, so only an agent is told in words.
local Common = require("./common")
local Armoury = require("./armoury")
local Core = Common.Core

-- What it can put on show, in the order an answer is looked for when
-- `show` doesn't say. A press always says: it brings the popup's other
-- values along.
local SHOWS = { "style", "fighter", "weapon", "string", "blow", "page" }

function run(input)
	local args = input.arguments or {}
	local function shown(words, page)
		return { says = if input.caller == "person" then "" else words, page = page }
	end
	-- A press on a table's row brings the row.
	local row = type(args.row) == "table" and args.row or {}
	local style, fighter, weapon = Common.given(args.style), Common.given(args.fighter), Common.given(args.weapon)
	local string_of = Common.given(row.move) or args.string
	local blow, page = Common.given(row.blow) or Common.given(args.blow), Common.given(args.page)
	local given = { style = style, fighter = fighter, weapon = weapon, string = string_of, blow = blow, page = page }
	local show = Common.given(args.show)
	for _, what in ipairs(SHOWS) do
		show = show or (given[what] and what)
	end
	if show == nil or given[show] == nil then
		error("Name a style, a fighter, a Weapon, some moves, a blow or a page to show.", 0)
	elseif show == "style" then
		if Core.STYLES[style] == nil then
			error("There is no style called " .. style .. ". Pick " .. Common.list_of(Core.STYLE_ORDER, "or") .. ".", 0)
		end
		Common.show(Common.PANEL, { style = style, string = "" })
		return shown("Showing " .. Core.STYLES[style].label .. ".", page)
	elseif show == "fighter" then
		local f = Common.fighter(fighter)
		Common.show(Common.PANEL, { fighter = fighter, from = "fighter", string = "" })
		return shown("Showing " .. f.name .. ".", page)
	elseif show == "weapon" then
		local held = Armoury.need(weapon)
		Common.show(Common.PANEL, { weapon = held.id, from = if page == "frames" then "weapon" else nil, string = "" })
		return shown("Showing " .. held.name .. ".", page)
	elseif show == "string" then
		Common.show(Common.PANEL, { string = string_of })
		return shown(if string_of == "" then "Showing every move." else "Showing " .. string_of .. ".", page)
	elseif show == "blow" then
		if Core.SHAPES[blow] == nil then
			error("There is no blow called " .. blow .. ". Pick " .. Common.list_of(Core.SHAPE_ORDER, "or") .. ".", 0)
		end
		Common.show(Common.PANEL, { blow = blow })
		return shown("Showing the " .. blow .. ".", page)
	end
	return shown("Opened " .. page .. ".", page)
end
