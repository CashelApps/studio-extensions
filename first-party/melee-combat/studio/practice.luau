-- The practice tool: two stand-ins of the player beside it, one throwing a
-- move set's or a Weapon's strings over and over and the other taking,
-- blocking, parrying or dodging them. The popup tries it out on a copy of the game, so it only
-- reads the game and answers edits.
local Common = require("./common")
local Frames = require("./frames")
local Armoury = require("./armoury")
local Core = Common.Core

function run(input)
	local args = input.arguments or {}
	-- Moves still being drawn are played as they are drawn, and a Weapon's
	-- when there are none.
	local f = Common.meant({ moves = args.moves, weapon = args.weapon, style = Common.given(args.style) or Core.STYLE_ORDER[1] })
	local feel = Common.given(args.feel) or "balanced"
	local drill = Common.given(args.drill) or "stands"
	if Common.FEELS[feel] == nil or Common.DRILLS[drill] == nil then
		error("Pick a feel and a drill from the lists.", 0)
	end
	local outline = Common.outline()
	if outline.player == nil then
		error("The game has no player yet, so there is nobody to stand in for.", 0)
	end
	if not outline.taken then
		error("Press Make the fighter first. It brings the fighter into your game, and then this plays.", 0)
	end
	local node = Common.object(outline.player)
	local set = f.set
	if #set.order == 0 then
		error("There are no moves to practise yet.", 0)
	end
	local plays = Common.given(args.plays) or Frames.show_off(set, f.rules)

	local one, edits = Common.double(node, "Practice fighter", Common.beside(outline, node, 1, 2.5))
	local two, more = Common.double(node, "Practice partner", Common.beside(outline, node, 3, 2.5), "#9fc6ffff", one)
	table.move(more, 1, #more, #edits + 1, edits)
	for _, side in ipairs({
		{ id = one, plays = string.sub(plays, 1, 400), style = f.style, moves = if f.own then f.text else "", weapon = f.holds },
		{ id = two, plays = Common.DRILLS[drill].plays, style = f.style, moves = if f.own then f.text else "" },
	}) do
		Common.give(edits, node, side.id, "health", "health", { most = { int = 100 }, when_out = { text = "stay" } })
		local settings = Common.feel_settings(feel)
		settings.style, settings.moves = { text = side.style }, { text = side.moves }
		settings.plays, settings.power = { text = side.plays }, { number = 1 }
		-- Nobody plays either of them, so each has to be told to fight.
		settings.hits = { text = "everyone" }
		-- A copy holds what the player does, until it is told otherwise.
		local at, had = Common.behaviour(node, Common.FIGHTER)
		if side.weapon then
			settings.weapon = { data = side.weapon.id }
		elseif had and had.weapon then
			edits[#edits + 1] = Armoury.let_go(side.id, at)
		end
		Common.give(edits, node, side.id, Common.FIGHT_ID, Common.FIGHTER, settings)
		Common.give_facing(edits, outline, node, side.id)
		Common.give_looks(edits, outline, node, side.id, 0)
	end
	studio.apply_game_edits({ edits = edits, reason = "Add a pair to practise with" })
	return {
		objects = { one, two },
		plays = plays,
		says = f.name .. ", played against a partner that " .. string.lower(Common.DRILLS[drill].label) .. ". It does: " .. plays .. ".",
	}
end
